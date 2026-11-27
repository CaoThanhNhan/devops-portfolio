# Stage 1: dependencies
FROM python:3.12-slim AS builder
WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Stage 2: test image. The pipeline builds this target and runs lint and tests inside it,
# so the Jenkins server itself needs no Python.
FROM builder AS test
WORKDIR /src
COPY app/ .
RUN pip install --no-cache-dir -r requirements-dev.txt
CMD ["sh", "-c", "ruff check . && pytest -q --junitxml=/tmp/junit.xml"]

# Stage 3: runtime image, non-root
FROM python:3.12-slim AS runtime
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} \
    PATH="/opt/venv/bin:$PATH" \
    PYTHONUNBUFFERED=1
RUN useradd --uid 10001 --create-home appuser \
 && mkdir /data && chown 10001 /data   # a volume mounted here inherits this ownership
COPY --from=builder /opt/venv /opt/venv
WORKDIR /app
COPY app/app.py .
USER 10001
EXPOSE 8000
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "1", "--threads", "4", "--access-logfile", "-", "app:create_app_with_db()"]
