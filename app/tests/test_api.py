from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient

from devopspro.main import create_app


@pytest.fixture
def client() -> Iterator[TestClient]:
    with TestClient(create_app()) as c:
        yield c


def test_root(client: TestClient) -> None:
    r = client.get("/")
    assert r.status_code == 200
    assert r.json()["service"] == "devopspro"


def test_probes(client: TestClient) -> None:
    assert client.get("/healthz").json() == {"status": "ok"}
    assert client.get("/readyz").json() == {"status": "ready"}


def test_readiness_fails_after_shutdown() -> None:
    app = create_app()
    with TestClient(app) as c:
        assert c.get("/readyz").status_code == 200
    # After lifespan exit the app reports not-ready.
    c = TestClient(app)
    assert c.get("/readyz").status_code == 503


def test_metrics_exposed(client: TestClient) -> None:
    client.get("/")
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert "app_build_info" in body


def test_request_id_propagated(client: TestClient) -> None:
    r = client.get("/", headers={"x-request-id": "abc-123"})
    assert r.headers["x-request-id"] == "abc-123"


def test_item_crud(client: TestClient) -> None:
    assert client.get("/api/v1/items").json() == []
    created = client.post("/api/v1/items", json={"name": "widget"})
    assert created.status_code == 201
    item_id = created.json()["id"]
    assert client.get(f"/api/v1/items/{item_id}").json()["name"] == "widget"
    assert len(client.get("/api/v1/items").json()) == 1
    assert client.delete(f"/api/v1/items/{item_id}").status_code == 204
    assert client.get(f"/api/v1/items/{item_id}").status_code == 404
    assert client.delete(f"/api/v1/items/{item_id}").status_code == 404


def test_validation(client: TestClient) -> None:
    assert client.post("/api/v1/items", json={"name": ""}).status_code == 422
