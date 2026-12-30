"""Idempotently apply the Spinnaker application, canary config and pipelines.

Runs as an Argo CD PostSync Job inside the cluster and talks to Gate.
Stdlib only: no third-party packages.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request

GATE = os.environ.get("GATE_URL", "http://spin-gate.spinnaker:8084").rstrip("/")
DIR = os.path.dirname(os.path.abspath(__file__))
APP = "devopspro"
CANARY_NAME = "devopspro-slo"


def call(method: str, path: str, body: object | None = None) -> object:
    data = json.dumps(body).encode() if body is not None else None
    # GATE is a fixed in-cluster http URL, not user input.
    req = urllib.request.Request(GATE + path, data=data, method=method)  # noqa: S310
    req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=30) as resp:  # noqa: S310
        raw = resp.read()
        return json.loads(raw) if raw else None


def load(name: str) -> dict:
    with open(os.path.join(DIR, name)) as f:
        return json.load(f)


def wait_for_gate(timeout: int = 1800) -> None:
    deadline = time.time() + timeout
    while True:
        try:
            call("GET", "/health")
            return
        except (urllib.error.URLError, OSError) as exc:
            if time.time() > deadline:
                sys.exit(f"Gate not healthy after {timeout}s: {exc}")
            print("waiting for gate...", flush=True)
            time.sleep(15)


def ensure_application() -> None:
    app = load("application.json")
    task = {
        "application": APP,
        "description": f"Upsert application {APP}",
        "job": [{"type": "createApplication", "application": app}],
    }
    call("POST", "/tasks", task)  # createApplication upserts
    for _ in range(40):
        try:
            call("GET", f"/applications/{APP}")
            print(f"application {APP} ready", flush=True)
            return
        except urllib.error.HTTPError:
            time.sleep(3)
    sys.exit(f"application {APP} was not created")


def upsert_canary_config() -> str:
    config = load("canary-config.json")
    existing = call("GET", f"/v2/canaryConfig?application={APP}") or []
    match = next((c for c in existing if c.get("name") == CANARY_NAME), None)
    if match:
        call("PUT", f"/v2/canaryConfig/{match['id']}", config)
        config_id = match["id"]
    else:
        config_id = call("POST", "/v2/canaryConfig", config)["canaryConfigId"]
    print(f"canary config {CANARY_NAME} = {config_id}", flush=True)
    return config_id


def save_pipeline(name: str, canary_config_id: str) -> None:
    pipeline = load(name)
    for stage in pipeline["stages"]:
        if stage["type"] == "kayentaCanary":
            stage["canaryConfig"]["canaryConfigId"] = canary_config_id
    call("POST", "/pipelines", pipeline)  # saves by id: create or update
    print(f"pipeline {pipeline['name']} saved", flush=True)


def main() -> None:
    wait_for_gate()
    ensure_application()
    canary_id = upsert_canary_config()
    # Staging first: the prod pipeline's trigger references it by id.
    save_pipeline("deploy-staging.json", canary_id)
    save_pipeline("deploy-prod.json", canary_id)


if __name__ == "__main__":
    main()
