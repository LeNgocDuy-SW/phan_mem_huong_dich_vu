"""Recovery regressions with real service logic/private DBs, controlled lost replies."""
import concurrent.futures

import httpx
import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from test_backend_regressions import load_service, authorization, ORDER_BODY


@pytest.fixture
def cluster(load_service, monkeypatch):
    inventory = load_service("services/inventory_service/app/main.py")
    payment = load_service("services/payment_service/app/main.py")
    order = load_service("services/order_service/app/main.py")
    calls = {"gateway_charges": 0, "gateway_lookups": 0, "dependency_urls": []}
    gateway = {}

    class GatewayClient:
        def __init__(self, *args, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            pass

        async def post(self, url, json=None, headers=None):
            calls["gateway_charges"] += 1
            result = {"status": "SUCCESS", "gateway_ref_id": json["tx_id"]}
            gateway[json["tx_id"]] = result
            return httpx.Response(200, json=result)

        async def get(self, url, headers=None):
            calls["gateway_lookups"] += 1
            return httpx.Response(200, json=gateway.get(url.rsplit("/", 1)[-1], {"status": "PENDING"}))

    monkeypatch.setattr(payment.httpx, "AsyncClient", GatewayClient)
    with TestClient(inventory.app) as inventory_client, TestClient(payment.app) as payment_client, TestClient(order.app) as client:
        internal_headers = {"X-Internal-Token": inventory.internal.__globals__["INTERNAL"]}

        async def dependencies(request, url, method="POST", body=None):
            calls["dependency_urls"].append((method, url))
            if "/notifications" in url:
                return httpx.Response(200, json={"status": "DELIVERED"})
            service = inventory_client if "/inventory/" in url else payment_client
            path = "/api/v1" + url.split("/api/v1", 1)[1]
            return service.request(method, path, json=body, headers=internal_headers)

        monkeypatch.setattr(order, "call", dependencies)
        yield {"order": order, "inventory": inventory, "payment": payment, "client": client,
               "inventory_client": inventory_client, "payment_client": payment_client,
               "dependencies": dependencies, "calls": calls, "headers": internal_headers,
               "gateway_client_class": GatewayClient}


@pytest.mark.parametrize("stage", ["reserve", "charge"])
@pytest.mark.parametrize("response_lost_after_commit", [False, True])
def test_lost_reply_recovers_by_business_id_without_duplicate_effects(cluster, monkeypatch, stage, response_lost_after_commit):
    original = cluster["dependencies"]
    remaining = 1

    async def lost_reply(request, url, method="POST", body=None):
        nonlocal remaining
        if url.endswith("/" + stage) and remaining:
            remaining -= 1
            if response_lost_after_commit:
                await original(request, url, method, body)
            raise HTTPException(503, "Simulated response lost")
        return await original(request, url, method, body)

    monkeypatch.setattr(cluster["order"], "call", lost_reply)
    headers = {**authorization("customer1"), "X-Idempotency-Key": "recover-lost-reply"}
    client = cluster["client"]
    first = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
    assert first.status_code == 201
    initial = first.json()
    assert initial["status"] == ("INVENTORY_UNKNOWN" if stage == "reserve" else "PAYMENT_UNKNOWN")
    assert initial["requested_items"] == ORDER_BODY["items"]
    assert initial["payment_tx_id"] is None
    assert initial["workflow_step"] == ("RESERVING" if stage == "reserve" else "PAYMENT_REQUESTED")
    recovered = client.post(f"/api/v1/orders/{initial['id']}/reconcile", headers=headers)
    assert recovered.status_code == 200
    assert recovered.json()["status"] == "CONFIRMED"
    assert recovered.json()["payment_tx_id"]
    replay = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
    assert replay.status_code == 200
    assert replay.json()["id"] == initial["id"]
    assert replay.json()["status"] == "CONFIRMED"
    assert cluster["calls"]["gateway_charges"] == 1
    assert cluster["inventory_client"].get("/api/v1/menu").json()[0]["available_quantity"] == 29
    reservation = cluster["inventory_client"].get("/api/v1/inventory/reservations/" + initial["id"], headers=cluster["headers"])
    assert reservation.json()["status"] == "CONFIRMED"


def test_inventory_503_is_not_stock_failure_and_same_key_resumes(cluster, monkeypatch):
    original = cluster["dependencies"]
    first = True

    async def unavailable_once(request, url, method="POST", body=None):
        nonlocal first
        if url.endswith("/reserve") and first:
            first = False
            return httpx.Response(503, json={"detail": "Maintenance"})
        return await original(request, url, method, body)

    monkeypatch.setattr(cluster["order"], "call", unavailable_once)
    headers = {**authorization("customer1"), "X-Idempotency-Key": "infrastructure-outage"}
    result = cluster["client"].post("/api/v1/orders", json=ORDER_BODY, headers=headers)
    assert result.status_code == 201
    assert result.json()["status"] == "INVENTORY_UNKNOWN"
    assert result.json()["reason"] != "OUT_OF_STOCK"
    assert cluster["calls"]["gateway_charges"] == 0
    replay = cluster["client"].post("/api/v1/orders", json=ORDER_BODY, headers=headers)
    assert replay.json()["status"] == "CONFIRMED"
    assert cluster["calls"]["gateway_charges"] == 1


def test_pending_payment_is_only_looked_up_not_charged_again(cluster, monkeypatch):
    original = cluster["dependencies"]
    from services.common.runtime import write
    # Reproduce a durable Payment claim where the gateway result is not available.
    async def pending_charge(request, url, method="POST", body=None):
        if url.endswith("/charge"):
            tx = {"order_id": body["order_id"], "tx_id": "pending-transaction", "amount": body["amount"], "status": "PENDING"}
            with cluster["payment"].db.begin() as connection:
                write(connection, body["order_id"], tx)
            raise HTTPException(503, "Lost reply")
        return await original(request, url, method, body)

    monkeypatch.setattr(cluster["order"], "call", pending_charge)
    headers = {**authorization("customer1"), "X-Idempotency-Key": "pending-payment"}
    order = cluster["client"].post("/api/v1/orders", json=ORDER_BODY, headers=headers).json()
    for _ in range(2):
        result = cluster["client"].post(f"/api/v1/orders/{order['id']}/reconcile", headers=headers)
        assert result.json()["status"] == "PAYMENT_UNKNOWN"
        assert result.json()["payment_tx_id"] == "pending-transaction"
    assert cluster["calls"]["gateway_charges"] == 0
    assert cluster["calls"]["gateway_lookups"] == 2
    assert cluster["inventory_client"].get("/api/v1/menu").json()[0]["available_quantity"] == 29


def test_lookup_is_internal_and_missing_payment_does_not_create_one(cluster):
    payment = cluster["payment_client"]
    inventory = cluster["inventory_client"]
    for client, path in [(payment, "/api/v1/payments/orders/missing/verify"),
                         (inventory, "/api/v1/inventory/reservations/missing")]:
        assert client.get(path).status_code == 403
        assert client.get(path, headers=cluster["headers"]).status_code == 404
    assert cluster["calls"]["gateway_charges"] == 0
    from services.common.runtime import all_records
    with cluster["payment"].db.connect() as connection:
        assert all_records(connection, "") == []


@pytest.mark.parametrize("invalid_gateway_json", [None, [], {"unexpected":"response"}])
def test_invalid_gateway_lookup_preserves_unknown_instead_of_500(cluster, monkeypatch, invalid_gateway_json):
    from services.common.runtime import write
    with cluster["payment"].db.begin() as connection:
        write(connection, "unknown-order", {"order_id":"unknown-order", "tx_id":"unknown-tx", "amount":75000, "status":"UNKNOWN_TIMEOUT"})

    async def malformed(*args, **kwargs):
        return httpx.Response(200, json=invalid_gateway_json, content=b"null" if invalid_gateway_json is None else None)

    monkeypatch.setattr(cluster["gateway_client_class"], "get", malformed)
    response=cluster["payment_client"].get("/api/v1/payments/orders/unknown-order/verify", headers=cluster["headers"])
    assert response.status_code == 200
    assert response.json()["status"] == "UNKNOWN_TIMEOUT"
    assert cluster["calls"]["gateway_charges"] == 0


def test_recovery_rejects_other_customer(cluster, monkeypatch):
    async def lost(*args, **kwargs):
        raise HTTPException(503, "Lost")

    monkeypatch.setattr(cluster["order"], "call", lost)
    headers = {**authorization("customer1"), "X-Idempotency-Key": "private-order"}
    order = cluster["client"].post("/api/v1/orders", json=ORDER_BODY, headers=headers).json()
    assert cluster["client"].post(f"/api/v1/orders/{order['id']}/reconcile", headers=authorization("another-customer")).status_code == 403


def test_concurrent_recovery_preserves_one_charge_and_one_reservation(cluster, monkeypatch):
    original = cluster["dependencies"]
    first = True

    async def lost_payment_response(request, url, method="POST", body=None):
        nonlocal first
        response = await original(request, url, method, body)
        if url.endswith("/charge") and first:
            first = False
            raise HTTPException(503, "Lost after commit")
        return response

    monkeypatch.setattr(cluster["order"], "call", lost_payment_response)
    headers = {**authorization("customer1"), "X-Idempotency-Key": "parallel-recovery"}
    order = cluster["client"].post("/api/v1/orders", json=ORDER_BODY, headers=headers).json()
    def reconcile(_):
        return cluster["client"].post(f"/api/v1/orders/{order['id']}/reconcile", headers=headers)
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        results = list(pool.map(reconcile, range(2)))
    assert all(response.json()["status"] == "CONFIRMED" for response in results)
    assert cluster["calls"]["gateway_charges"] == 1
    assert cluster["inventory_client"].get("/api/v1/menu").json()[0]["available_quantity"] == 29
