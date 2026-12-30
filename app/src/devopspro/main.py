"""FastAPI application with health probes, Prometheus metrics and request tracing."""

import logging
import time
import uuid
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager
from threading import Lock

from fastapi import FastAPI, HTTPException, Request, Response, status
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel, Field

from devopspro import __version__
from devopspro.config import get_settings
from devopspro.log_config import configure_logging

logger = logging.getLogger("devopspro")

REQUESTS = Counter("http_requests_total", "Total HTTP requests", ["method", "route", "status"])
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency",
    ["method", "route"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5),
)
IN_FLIGHT = Gauge("http_requests_in_flight", "In-flight HTTP requests")
BUILD_INFO = Gauge("app_build_info", "Build information", ["version", "git_sha", "environment"])


class ItemIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    description: str | None = Field(default=None, max_length=500)


class Item(ItemIn):
    id: int


class ItemStore:
    """Thread-safe in-memory store. Swap for a real database in production."""

    def __init__(self) -> None:
        self._items: dict[int, Item] = {}
        self._next_id = 1
        self._lock = Lock()

    def list(self) -> list[Item]:
        return list(self._items.values())

    def get(self, item_id: int) -> Item | None:
        return self._items.get(item_id)

    def create(self, data: ItemIn) -> Item:
        with self._lock:
            item = Item(id=self._next_id, **data.model_dump())
            self._items[item.id] = item
            self._next_id += 1
            return item

    def delete(self, item_id: int) -> bool:
        with self._lock:
            return self._items.pop(item_id, None) is not None


def create_app() -> FastAPI:
    settings = get_settings()
    configure_logging(settings.log_level)
    state = {"ready": False}

    @asynccontextmanager
    async def lifespan(_: FastAPI) -> AsyncIterator[None]:
        BUILD_INFO.labels(settings.version, settings.git_sha, settings.environment).set(1)
        state["ready"] = True
        logger.info("startup complete")
        yield
        # Fail readiness first so the load balancer drains traffic before shutdown.
        state["ready"] = False
        logger.info("shutting down")

    app = FastAPI(title=settings.name, version=__version__, lifespan=lifespan)
    store = ItemStore()

    @app.middleware("http")
    async def observe(
        request: Request, call_next: Callable[[Request], Awaitable[Response]]
    ) -> Response:
        request_id = request.headers.get("x-request-id", str(uuid.uuid4()))
        start = time.perf_counter()
        IN_FLIGHT.inc()
        try:
            response = await call_next(request)
        finally:
            IN_FLIGHT.dec()
        route = request.scope.get("route")
        route_path = getattr(route, "path", "unmatched")
        elapsed = time.perf_counter() - start
        REQUESTS.labels(request.method, route_path, str(response.status_code)).inc()
        LATENCY.labels(request.method, route_path).observe(elapsed)
        response.headers["x-request-id"] = request_id
        if route_path not in ("/healthz", "/readyz", "/metrics"):
            logger.info(
                "request",
                extra={
                    "request_id": request_id,
                    "method": request.method,
                    "path": request.url.path,
                    "status": response.status_code,
                    "duration_ms": round(elapsed * 1000, 2),
                },
            )
        return response

    @app.get("/")
    def root() -> dict[str, str]:
        return {
            "service": settings.name,
            "version": settings.version,
            "environment": settings.environment,
        }

    @app.get("/healthz", include_in_schema=False)
    def liveness() -> dict[str, str]:
        return {"status": "ok"}

    @app.get("/readyz", include_in_schema=False)
    def readiness(response: Response) -> dict[str, str]:
        if not state["ready"]:
            response.status_code = status.HTTP_503_SERVICE_UNAVAILABLE
            return {"status": "not ready"}
        return {"status": "ready"}

    @app.get("/metrics", include_in_schema=False)
    def metrics() -> Response:
        return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)

    @app.get("/api/v1/items")
    def list_items() -> list[Item]:
        return store.list()

    @app.post("/api/v1/items", status_code=status.HTTP_201_CREATED)
    def create_item(data: ItemIn) -> Item:
        return store.create(data)

    @app.get("/api/v1/items/{item_id}")
    def get_item(item_id: int) -> Item:
        item = store.get(item_id)
        if item is None:
            raise HTTPException(status_code=404, detail="item not found")
        return item

    @app.delete("/api/v1/items/{item_id}", status_code=status.HTTP_204_NO_CONTENT)
    def delete_item(item_id: int) -> Response:
        if not store.delete(item_id):
            raise HTTPException(status_code=404, detail="item not found")
        return Response(status_code=status.HTTP_204_NO_CONTENT)

    return app


app = create_app()
