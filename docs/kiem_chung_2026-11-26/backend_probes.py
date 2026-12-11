"""Read-only backend audit probes using isolated SQLite and simulated dependencies.

Run from the repository root: py -3.14 .runtime/audit-20261126/backend_probes.py
No live service, demo database, or application source is modified.
"""

import importlib.util
import json
import logging
import os
from pathlib import Path
import shutil
import sys
import uuid
from datetime import datetime, timedelta, timezone

import httpx
import jwt
from fastapi import HTTPException
from fastapi.testclient import TestClient

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from services.common.runtime import ENGINE_NAMES, SECRET


OUTPUT = Path(__file__).with_name("backend-probes.json")
WORK = ROOT / ".runtime" / ("audit-backend-" + uuid.uuid4().hex)


def run():
    logging.disable(logging.INFO)
    WORK.mkdir(parents=True)
    previous_url = os.environ.get("DATABASE_URL")
    service = None
    evidence = {
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "method": "FastAPI TestClient; private temporary SQLite; dependencies simulated at Order.call seam",
        "scope": "Targeted diagnostic probes; not a full end-to-end HTTP or PostgreSQL test",
        "command": "py -3.14 .runtime/audit-20261126/backend_probes.py",
        "application_modified": False,
        "demo_database_modified": False,
        "probes": [],
    }
    try:
        os.environ["DATABASE_URL"] = "sqlite:///" + str(WORK / "order.db")
        spec = importlib.util.spec_from_file_location("audit_order", ROOT / "services/order_service/app/main.py")
        service = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(service)
        token = jwt.encode(
            {"user_id": "auditcustomer", "role": "CUSTOMER", "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
            SECRET,
            algorithm="HS256",
        )
        body = {"table_number": 1, "items": [{"item_id": 1, "quantity": 1}]}
        with TestClient(service.app) as client:
            for case in ("reserve_connection_lost", "payment_response_lost", "inventory_http_503"):
                calls = []

                async def fake(request, url, method="POST", body=None):
                    calls.append(url)
                    if case == "inventory_http_503":
                        return httpx.Response(503, json={"detail": "Service unavailable"})
                    if url.endswith("/reserve") and case != "reserve_connection_lost":
                        return httpx.Response(200, json={
                            "total_amount": 75000,
                            "items": [{"item_id": 1, "item_name": "Pho", "quantity": 1, "unit_price": 75000}],
                        })
                    # This is exactly the outcome of Order.call's RequestError handler.
                    raise HTTPException(503, "Dependent service unavailable; retry safely with the same key")

                service.call = fake
                headers = {
                    "Authorization": "Bearer " + token,
                    "X-Idempotency-Key": case,
                    "X-Correlation-ID": case,
                }
                response = client.post("/api/v1/orders", json=body, headers=headers)
                probe = {
                    "scenario": case,
                    "request": {"method": "POST", "path": "/api/v1/orders", "body": body, "idempotency_key": case},
                    "create_http": response.status_code,
                    "create_body": response.json(),
                }
                if "id" in response.json():
                    count = len(calls)
                    reconciliation = client.post("/api/v1/orders/" + response.json()["id"] + "/reconcile", headers=headers)
                    replay = client.post("/api/v1/orders", json=body, headers=headers)
                    probe.update({
                        "reconcile_http": reconciliation.status_code,
                        "reconcile_body": reconciliation.json(),
                        "replay_http": replay.status_code,
                        "replay_body": replay.json(),
                        "new_dependency_calls_after_reconcile_and_replay": len(calls) - count,
                        "observed_gap": "PAYMENT_UNKNOWN with null payment_tx_id; reconcile and replay perform no recovery calls",
                        "source": "services/order_service/app/main.py:56,68-79,117-118",
                    })
                else:
                    orders = client.get("/api/v1/orders", headers=headers).json()
                    persisted = next(order for order in orders if order["correlation_id"] == case)
                    probe.update({
                        "persisted_order": persisted,
                        "observed_gap": "Inventory HTTP 503 is classified as Stock unavailable / CANCELLED / OUT_OF_STOCK",
                        "source": "services/order_service/app/main.py:62-66",
                    })
                probe["dependency_calls"] = calls
                evidence["probes"].append(probe)

            operation = client.get("/openapi.json").json()["paths"]["/api/v1/orders"]["post"]
            evidence["openapi_probe"] = {
                "operation": "POST /api/v1/orders",
                "security": operation.get("security"),
                "parameters": operation.get("parameters"),
                "responses": operation["responses"],
                "observed_gap": "Required headers/auth are absent from OpenAPI; output schema is empty; business error responses are absent",
                "source": "services/order_service/app/main.py:31-34; services/common/runtime.py:55-64",
            }
        OUTPUT.write_text(json.dumps(evidence, ensure_ascii=False, indent=2), encoding="utf-8")
        print(str(OUTPUT))
    finally:
        if service is not None:
            service.db.dispose()
            ENGINE_NAMES.pop(service.db, None)
        if previous_url is None:
            os.environ.pop("DATABASE_URL", None)
        else:
            os.environ["DATABASE_URL"] = previous_url
        assert WORK.resolve().is_relative_to(ROOT / ".runtime")
        shutil.rmtree(WORK)


if __name__ == "__main__":
    run()
