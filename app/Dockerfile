# syntax=docker/dockerfile:1

############################
# Stage 1: builder
# Installs dependencies into an isolated virtualenv.
# Build tools and pip cache stay here and never reach the final image.
############################
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Copy only requirements first -> better layer caching
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt


############################
# Stage 2: runtime
# Minimal image: only the venv + application code, runs as non-root.
############################
FROM python:3.12-slim AS runtime

LABEL org.opencontainers.image.title="maxim-gonik-app" \
      org.opencontainers.image.description="Flask welcome app for the DevOps EKS assignment"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    PORT=5000

# Create an unprivileged user
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app

WORKDIR /app

# Bring the ready virtualenv from the builder stage
COPY --from=builder /opt/venv /opt/venv

# Application code
COPY --chown=app:app app.py .
COPY --chown=app:app templates/ templates/

USER 10001

EXPOSE 5000

# Container-level health check (Kubernetes will use its own probes on /health)
# JSON (exec) form: no shell needed, signals handled correctly (hadolint DL3025)
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:5000/health').status==200 else 1)"]

# Production WSGI server instead of Flask's dev server.
# 1 worker + threads keeps Prometheus metrics in a single process.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "--access-logfile", "-", "app:app"]
