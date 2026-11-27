import pytest

from app import create_app


@pytest.fixture()
def client(tmp_path):
    app = create_app(f"sqlite:///{tmp_path}/test.db")
    app.init_db()
    return app.test_client()


def test_healthz(client):
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.get_json()["status"] == "ok"


def test_readyz_ok(client):
    assert client.get("/readyz").status_code == 200


def test_readyz_fails_without_database(tmp_path):
    app = create_app(f"sqlite:///{tmp_path}/missing-dir/test.db")
    assert app.test_client().get("/readyz").status_code == 503


def test_create_and_list_deployment(client):
    payload = {"service": "api", "version": "1.2.0", "environment": "staging"}
    assert client.post("/api/deployments", json=payload).status_code == 201
    rows = client.get("/api/deployments").get_json()
    assert len(rows) == 1
    assert rows[0]["service"] == "api"
    assert rows[0]["version"] == "1.2.0"


def test_newest_first(client):
    for version in ("1.0.0", "1.1.0"):
        client.post(
            "/api/deployments",
            json={"service": "api", "version": version, "environment": "dev"},
        )
    rows = client.get("/api/deployments").get_json()
    assert [row["version"] for row in rows] == ["1.1.0", "1.0.0"]


@pytest.mark.parametrize(
    "payload",
    [
        {},
        {"service": "api", "environment": "dev"},
        {"service": "api", "version": "1", "environment": "moon"},
    ],
)
def test_rejects_bad_input(client, payload):
    assert client.post("/api/deployments", json=payload).status_code == 400


def test_metrics_exposed(client):
    client.get("/healthz")
    body = client.get("/metrics").get_data(as_text=True)
    assert "http_requests_total" in body
    assert "http_request_duration_seconds" in body
