"""Maxim Gonik DevOps project - simple Flask web app."""
import os
import socket

from flask import Flask, jsonify, render_template
from prometheus_flask_exporter import PrometheusMetrics

app = Flask(__name__)

# Exposes /metrics for Prometheus (used later for the monitoring bonus)
metrics = PrometheusMetrics(app)
metrics.info("app_info", "Application info", version=os.getenv("APP_VERSION", "dev"))

APP_VERSION = os.getenv("APP_VERSION", "dev")
ENVIRONMENT = os.getenv("ENVIRONMENT", "local")


@app.route("/")
def index():
    return render_template(
        "index.html",
        version=APP_VERSION,
        environment=ENVIRONMENT,
        hostname=socket.gethostname(),  # in Kubernetes this is the pod name
    )


@app.route("/health")
@metrics.do_not_track()
def health():
    """Liveness/readiness probe endpoint for Kubernetes."""
    return jsonify(status="ok"), 200


if __name__ == "__main__":
    # Local development only - in the container gunicorn runs the app
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")))
