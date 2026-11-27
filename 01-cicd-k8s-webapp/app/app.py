"""Deploy Log: a small service that records deployments.

Endpoints
  GET  /healthz          liveness, never touches the database
  GET  /readyz           readiness, fails when the database is unreachable
  GET  /metrics          Prometheus metrics
  GET  /api/deployments  list recorded deployments (newest first)
  POST /api/deployments  record a deployment {service, version, environment}
"""
import os
import sqlite3
import time
from contextlib import closing

from flask import Flask, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

REQUESTS = Counter(
    "http_requests_total", "HTTP requests", ["method", "path", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds", "Request latency in seconds", ["path"]
)
DEPLOYMENTS = Counter(
    "deployments_recorded_total", "Deployments recorded", ["environment"]
)

ALLOWED_ENVIRONMENTS = {"dev", "staging", "production"}
KNOWN_PATHS = {"/healthz", "/readyz", "/metrics", "/api/deployments"}


def create_app(database_url=None):
    app = Flask(__name__)
    app.config["DATABASE_URL"] = database_url or os.environ.get(
        "DATABASE_URL", "sqlite:///deploylog.db"
    )
    app.config["APP_VERSION"] = os.environ.get("APP_VERSION", "dev")
    # With DB_HOST set (and no explicit URL), connect with separate parameters,
    # so a password containing @ : or / needs no URL-encoding.
    use_params = (
        database_url is None
        and "DATABASE_URL" not in os.environ
        and "DB_HOST" in os.environ
    )

    def is_sqlite():
        return not use_params and app.config["DATABASE_URL"].startswith("sqlite:///")

    def connect():
        url = app.config["DATABASE_URL"]
        if is_sqlite():
            conn = sqlite3.connect(url[len("sqlite:///"):])
            conn.row_factory = sqlite3.Row
            return conn, "?"
        import psycopg2  # only needed with PostgreSQL
        import psycopg2.extras

        options = {
            "connect_timeout": 3,
            "cursor_factory": psycopg2.extras.RealDictCursor,
        }
        if use_params:
            conn = psycopg2.connect(
                host=os.environ["DB_HOST"],
                port=os.environ.get("DB_PORT", "5432"),
                dbname=os.environ.get("DB_NAME", "deploylog"),
                user=os.environ.get("DB_USER", "deploylog"),
                password=os.environ.get("DB_PASSWORD", ""),
                **options,
            )
        else:
            conn = psycopg2.connect(url, **options)
        return conn, "%s"

    def get_db():
        if "db" not in g:
            g.db, g.placeholder = connect()
        return g.db, g.placeholder

    @app.teardown_appcontext
    def close_db(_exc):
        db = g.pop("db", None)
        if db is not None:
            db.close()

    def init_db():
        conn, _ = connect()
        serial = (
            "INTEGER PRIMARY KEY AUTOINCREMENT" if is_sqlite() else "SERIAL PRIMARY KEY"
        )
        with closing(conn.cursor()) as cur:
            cur.execute(
                f"""CREATE TABLE IF NOT EXISTS deployments (
                        id {serial},
                        service TEXT NOT NULL,
                        version TEXT NOT NULL,
                        environment TEXT NOT NULL,
                        created_at TEXT NOT NULL
                    )"""
            )
        conn.commit()
        conn.close()

    app.init_db = init_db

    @app.before_request
    def start_timer():
        g.start = time.perf_counter()

    @app.after_request
    def record_metrics(response):
        # Unknown paths share one label so scanners cannot blow up cardinality.
        path = request.path if request.path in KNOWN_PATHS else "other"
        LATENCY.labels(path).observe(time.perf_counter() - g.start)
        REQUESTS.labels(request.method, path, response.status_code).inc()
        return response

    @app.get("/healthz")
    def healthz():
        return jsonify(status="ok", version=app.config["APP_VERSION"])

    @app.get("/readyz")
    def readyz():
        try:
            db, _ = get_db()
            with closing(db.cursor()) as cur:
                cur.execute("SELECT 1")
            return jsonify(status="ready")
        except Exception as exc:  # noqa: BLE001 - the probe needs a 503, not a crash
            return jsonify(status="not ready", error=type(exc).__name__), 503

    @app.get("/metrics")
    def metrics():
        return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}

    @app.get("/api/deployments")
    def list_deployments():
        db, _ = get_db()
        with closing(db.cursor()) as cur:
            cur.execute(
                "SELECT id, service, version, environment, created_at "
                "FROM deployments ORDER BY id DESC LIMIT 50"
            )
            rows = [dict(row) for row in cur.fetchall()]
        return jsonify(rows)

    @app.post("/api/deployments")
    def add_deployment():
        data = request.get_json(silent=True) or {}
        service = str(data.get("service", "")).strip()
        version = str(data.get("version", "")).strip()
        environment = str(data.get("environment", "")).strip()
        if not service or not version:
            return jsonify(error="service and version are required"), 400
        if environment not in ALLOWED_ENVIRONMENTS:
            return (
                jsonify(error=f"environment must be one of {sorted(ALLOWED_ENVIRONMENTS)}"),
                400,
            )
        created_at = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        db, ph = get_db()
        with closing(db.cursor()) as cur:
            cur.execute(
                "INSERT INTO deployments (service, version, environment, created_at) "
                f"VALUES ({ph}, {ph}, {ph}, {ph})",
                (service, version, environment, created_at),
            )
        db.commit()
        DEPLOYMENTS.labels(environment).inc()
        return (
            jsonify(
                service=service,
                version=version,
                environment=environment,
                created_at=created_at,
            ),
            201,
        )

    return app


def create_app_with_db(attempts=30, delay=2.0):
    """Entry point for gunicorn: creates the table before serving.

    The database may still be starting (first deploy, restart), so retry
    for about a minute instead of crashing on the first refused connection.
    """
    application = create_app()
    for attempt in range(1, attempts + 1):
        try:
            application.init_db()
            break
        except Exception as exc:  # any connection error means "wait and retry"
            if attempt == attempts:
                raise
            print(f"database not ready ({type(exc).__name__}), retry {attempt}/{attempts}")
            time.sleep(delay)
    return application


if __name__ == "__main__":
    create_app_with_db().run(host="0.0.0.0", port=8000)
