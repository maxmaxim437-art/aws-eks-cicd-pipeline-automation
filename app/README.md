# Maxim Gonik Project – Flask App

Simple Flask web app showing **"WELCOME TO MAXIM GONIK PROJECT"**, containerized with a **multi-stage Dockerfile**.

## Structure

```
app/
├── app.py              # Flask app: /  , /health , /metrics
├── requirements.txt    # Pinned dependencies
├── templates/index.html
├── Dockerfile          # Multi-stage build (builder -> runtime)
└── .dockerignore
```

## Endpoints

| Path       | Purpose                                         |
|------------|-------------------------------------------------|
| `/`        | Welcome page (shows version, env and pod name)  |
| `/health`  | Health check for Kubernetes probes              |
| `/metrics` | Prometheus metrics (for the monitoring bonus)   |

## Environment variables

| Variable      | Default | Description                 |
|---------------|---------|-----------------------------|
| `APP_VERSION` | `dev`   | Shown on the page / metrics |
| `ENVIRONMENT` | `local` | Shown on the page           |

## Dockerfile – best practices used

- **Multi-stage build**: `builder` installs dependencies into a virtualenv; `runtime` copies only the venv + code. No pip cache or build leftovers in the final image.
- **Slim base image** (`python:3.12-slim`) – smaller size and attack surface.
- **Layer caching**: `requirements.txt` is copied before the code.
- **Non-root user** (UID 10001).
- **Gunicorn** production server instead of the Flask dev server.
- **HEALTHCHECK** on `/health`.
- `.dockerignore` keeps the build context small.

## Run locally

```bash
# Without Docker
pip install -r requirements.txt
python app.py            # http://localhost:5000

# With Docker
docker build -t maxim-gonik-app:local .
docker run --rm -p 5000:5000 -e APP_VERSION=1.0.0 maxim-gonik-app:local
```

## Build and push to AWS ECR

Prerequisite: the ECR repository was created by Terraform (`terraform output ecr_repository_url`).

```bash
export AWS_REGION=<your-region>
export AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export ECR_REPO=<repo-name>            # e.g. maxim-gonik-app
export IMAGE_TAG=$(git rev-parse --short HEAD)
export ECR_URL=$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/$ECR_REPO

# 1. Login to ECR
aws ecr get-login-password --region $AWS_REGION \
  | docker login --username AWS --password-stdin $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com

# 2. Build (linux/amd64 to match EKS nodes, also from a Mac M1/M2)
docker build --platform linux/amd64 -t $ECR_URL:$IMAGE_TAG .

# 3. Push
docker push $ECR_URL:$IMAGE_TAG
```

> In CI this is done automatically by the GitHub Actions workflow on every push to `main`.
