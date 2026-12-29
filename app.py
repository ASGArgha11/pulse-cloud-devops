import os
from time import monotonic

from flask import Flask, Response, g, request, send_file
from prometheus_client import Gauge
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from redis import Redis, RedisError

app = Flask(__name__)
ready = Gauge("pulse_ready", "Redis connectivity")
db = Redis.from_url(
    os.getenv("REDIS_URL", "redis://localhost:6379"),
    socket_timeout=1,
    socket_connect_timeout=1,
)
requests = Counter("pulse_requests", "API responses", ["status"])
latency = Histogram(
    "pulse_seconds", "API duration", buckets=(0.05, 0.1, 0.25, 0.5, 1, 2)
)


@app.before_request
def begin():
    g.start = monotonic()


@app.after_request
def finish(response):
    if request.path == "/api/vote":
        requests.labels(str(response.status_code)).inc()
        latency.observe(monotonic() - g.start)
    response.headers["X-Content-Type-Options"] = "nosniff"
    return response


@app.errorhandler(RedisError)
def unavailable(error):
    return {"error": "Storage unavailable"}, 503


@app.get("/")
def home():
    return send_file("index.html")


@app.get("/health")
def health():
    return {"ready": bool(db.ping())}


@app.get("/metrics")
def metrics():
    try:
        ok = int(db.ping())
    except RedisError:
        ok = 0
    ready.set(ok)
    return Response(generate_latest(), content_type=CONTENT_TYPE_LATEST)


@app.route("/api/vote", methods=["GET", "POST"])
def vote():
    if request.method == "POST":
        data = request.get_json(silent=True)
        if not isinstance(data, dict) or data.get("topic") not in (
            "Docker",
            "Linux",
            "Monitoring",
        ):
            return {"error": "Unknown topic"}, 400
        db.hincrby("votes", data["topic"], 1)
    return {k.decode(): int(v) for k, v in db.hgetall("votes").items()}
