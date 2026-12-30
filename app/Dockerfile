# syntax=docker/dockerfile:1.7
# ---------- Build stage: resolve and build wheels ----------
FROM python:3.15-slim AS builder

ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /build

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY pyproject.toml ./
COPY src ./src
RUN pip install . \
 # pip is not needed at runtime and vendors its own (often vulnerable) libraries.
 && pip uninstall -y pip

# ---------- Runtime stage: minimal, non-root ----------
FROM python:3.15-slim AS runtime

ARG VERSION=dev
ARG GIT_SHA=unknown

LABEL org.opencontainers.image.title="devopspro" \
      org.opencontainers.image.description="Reference microservice demonstrating modern DevOps practices" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.licenses="MIT"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    APP_VERSION=${VERSION} \
    APP_GIT_SHA=${GIT_SHA}

RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app \
 # Drop the base image's pip/ensurepip: no package installs happen at runtime.
 && rm -rf /usr/local/bin/pip* /usr/local/lib/python3*/site-packages/pip* /usr/local/lib/python3*/ensurepip

COPY --from=builder /opt/venv /opt/venv

USER 10001:10001
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=2).status == 200 else 1)"]

ENTRYPOINT ["uvicorn", "devopspro.main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log", "--timeout-graceful-shutdown", "20"]
