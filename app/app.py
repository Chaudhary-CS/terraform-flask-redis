import os
import socket

import redis
from flask import Flask, jsonify

REDIS_HOST = os.environ.get("REDIS_HOST", "redis")
REDIS_PORT = int(os.environ.get("REDIS_PORT", "6379"))
COUNTER_KEY = "visits"

app = Flask(__name__)
db = redis.Redis(host=REDIS_HOST, port=REDIS_PORT, decode_responses=True, socket_timeout=2)


@app.route("/")
def index():
    visits = db.incr(COUNTER_KEY)
    return jsonify(message="Hello from Flask + Redis", visits=visits, served_by=socket.gethostname())


@app.route("/count")
def count():
    # Read the counter without incrementing it, used by the persistence test
    return jsonify(visits=int(db.get(COUNTER_KEY) or 0))


@app.route("/health")
def health():
    try:
        db.ping()
        aof = db.config_get("appendonly").get("appendonly")
        return jsonify(status="ok", redis_host=REDIS_HOST, redis="reachable", appendonly=aof)
    except redis.RedisError as exc:
        return jsonify(status="degraded", redis_host=REDIS_HOST, redis=str(exc)), 503


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
