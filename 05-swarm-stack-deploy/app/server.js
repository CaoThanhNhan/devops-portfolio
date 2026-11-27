// Minimal Express-free HTTP service so the stack has something real to run.
const http = require("http");
const { Client } = require("pg");

const port = Number(process.env.PORT || 3000);

async function dbOk() {
  const client = new Client({
    host: process.env.DB_HOST || "db",
    port: Number(process.env.DB_PORT || 5432),
    user: process.env.DB_USER || "app",
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME || "app",
    connectionTimeoutMillis: 2000,
  });
  try {
    await client.connect();
    const r = await client.query("select count(*)::int as n from items");
    return { ok: true, items: r.rows[0].n };
  } catch (e) {
    return { ok: false, error: e.code || e.message };
  } finally {
    await client.end().catch(() => {});
  }
}

http
  .createServer(async (req, res) => {
    // Liveness: the process answers. Swarm's health check uses this, so a slow database
    // does not make Swarm kill every app replica.
    if (req.url === "/api/health") {
      res.writeHead(200, { "content-type": "application/json" });
      return res.end(JSON.stringify({ status: "ok", host: process.env.HOSTNAME }));
    }
    // Readiness: the database answers too.
    if (req.url === "/api/ready") {
      const db = await dbOk();
      res.writeHead(db.ok ? 200 : 503, { "content-type": "application/json" });
      return res.end(JSON.stringify({ status: db.ok ? "ok" : "degraded", db, host: process.env.HOSTNAME }));
    }
    res.writeHead(200, { "content-type": "text/plain" });
    res.end("swarm-demo " + (process.env.APP_VERSION || "dev") + "\n");
  })
  .listen(port, () => console.log("listening on " + port));
