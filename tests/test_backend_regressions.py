"""Backend regressions with private SQLite databases; no running services needed."""
import concurrent.futures
import hashlib
import importlib.util
import json
import shutil
import threading
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import httpx
import jwt
import pytest
from fastapi.testclient import TestClient

from services.common.runtime import ENGINE_NAMES, SECRET, read, write


@pytest.fixture
def load_service(monkeypatch):
    # pytest's private temporary-directory ACLs are not usable in some Windows
    # workspace sandboxes. Keep the databases in a unique writable workspace path.
    tmp_path = Path(__file__).resolve().parents[1] / ".runtime" / ("regression-" + uuid.uuid4().hex)
    tmp_path.mkdir(parents=True)
    loaded = []

    def load(relative_path):
        module_name = "regression_" + uuid.uuid4().hex
        monkeypatch.setenv("DATABASE_URL", f"sqlite:///{tmp_path / (module_name + '.db')}")
        path = Path(__file__).resolve().parents[1] / relative_path
        spec = importlib.util.spec_from_file_location(module_name, path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        loaded.append(module)
        return module

    yield load
    for module in loaded:
        ENGINE_NAMES.pop(module.db, None)
        module.db.dispose()
    shutil.rmtree(tmp_path)


def authorization(user_id, role="CUSTOMER"):
    token = jwt.encode(
        {"user_id": user_id, "role": role,
         "exp": datetime.now(timezone.utc) + timedelta(minutes=5)},
        SECRET, algorithm="HS256",
    )
    return {"Authorization": "Bearer " + token}


ORDER_BODY = {"table_number": 1, "items": [{"item_id": 1, "quantity": 1}]}


async def successful_dependencies(request, url, method="POST", body=None):
    if url.endswith("/reserve"):
        return httpx.Response(200, json={
            "total_amount": 75000,
            "items": [{"item_id": 1, "item_name": "Phở bò", "quantity": 1, "unit_price": 75000}],
        })
    if url.endswith("/charge"):
        return httpx.Response(200, json={"status": "SUCCESS", "tx_id": "tx-" + body["order_id"]})
    return httpx.Response(200, json={"status": "CONFIRMED"})


def test_idempotency_scope_cannot_collide_between_customers(load_service, monkeypatch):
    service = load_service("services/order_service/app/main.py")
    monkeypatch.setattr(service, "call", successful_dependencies)
    with TestClient(service.app) as client:
        first = client.post("/api/v1/orders", json=ORDER_BODY, headers={
            **authorization("customer:one"), "X-Idempotency-Key": "duplicate",
        })
        # Distinct customers use distinct tables; the key scope remains the subject.
        second = client.post("/api/v1/orders", json={**ORDER_BODY, 'table_number': 2}, headers={
            **authorization("customer"), "X-Idempotency-Key": "one:duplicate",
        })
    assert first.status_code == second.status_code == 201
    assert first.json()["id"] != second.json()["id"]
    assert second.json()["user_id"] == "customer"


def test_out_of_stock_replay_preserves_failure(load_service, monkeypatch):
    service = load_service("services/order_service/app/main.py")
    calls = []

    async def out_of_stock(*args, **kwargs):
        calls.append(args)
        return httpx.Response(409, json={"detail": "Stock conflict or sold out"})

    monkeypatch.setattr(service, "call", out_of_stock)
    headers = {**authorization("customer"), "X-Idempotency-Key": "out-of-stock"}
    with TestClient(service.app) as client:
        first = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
        replay = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
    assert first.status_code == replay.status_code == 409
    assert first.json() == replay.json() == {"detail": "Stock unavailable"}
    assert len(calls) == 1


def test_successful_order_replay_is_returned_without_another_charge(load_service, monkeypatch):
    service = load_service("services/order_service/app/main.py")
    calls = []

    async def dependencies(*args, **kwargs):
        calls.append(args[1])
        return await successful_dependencies(*args, **kwargs)

    monkeypatch.setattr(service, "call", dependencies)
    headers = {**authorization("customer"), "X-Idempotency-Key": "successful-order"}
    with TestClient(service.app) as client:
        first = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
        replay = client.post("/api/v1/orders", json=ORDER_BODY, headers=headers)
        conflict = client.post("/api/v1/orders", json={**ORDER_BODY, "table_number": 2}, headers=headers)
    assert first.status_code == 201
    assert replay.status_code == 200
    assert replay.json() == first.json()
    assert conflict.status_code == 409
    assert sum(url.endswith("/charge") for url in calls) == 1


@pytest.mark.parametrize("legacy_owner", ["customer", "customer:one"])
def test_legacy_idempotency_replay_checks_order_owner(load_service, monkeypatch, legacy_owner):
    service = load_service("services/order_service/app/main.py")
    monkeypatch.setattr(service, "call", successful_dependencies)
    order = {"id": "legacy-order", "user_id": legacy_owner, "table_number": 1 if legacy_owner == 'customer' else 2,
             "items": [], "total_amount": 75000, "status": "CONFIRMED",
             "payment_tx_id": "legacy-transaction", "correlation_id": "legacy"}
    service.save_order(order)
    payload = hashlib.sha256(json.dumps(ORDER_BODY, sort_keys=True).encode()).hexdigest()
    with service.db.begin() as connection:
        # The old user/key pairs customer:one + duplicate and customer +
        # one:duplicate produced this same record ID.
        write(connection, "idem:customer:one:duplicate", {
            "hash": payload, "order_id": order["id"], "response": order,
        })
    with TestClient(service.app) as client:
        response = client.post("/api/v1/orders", json=ORDER_BODY, headers={
            **authorization("customer"), "X-Idempotency-Key": "one:duplicate",
        })
    if legacy_owner == "customer":
        assert response.status_code == 200
        assert response.json()["id"] == order["id"]
    else:
        assert response.status_code == 201
        assert response.json()["id"] != order["id"]
        assert response.json()["user_id"] == "customer"


def test_registration_claim_is_atomic(load_service, monkeypatch):
    service = load_service("services/auth_service/app/main.py")
    barrier = threading.Barrier(2)
    original_hash = service.password_hash

    def hash_together(password, salt=None):
        barrier.wait(timeout=10)
        return original_hash(password, salt)

    monkeypatch.setattr(service, "password_hash", hash_together)

    def register(password):
        with TestClient(service.app, raise_server_exceptions=False) as client:
            return client.post("/api/v1/auth/register", json={
                "username": "same-customer", "password": password, "full_name": "Khách hàng",
            })

    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        responses = list(pool.map(register, ["first-password", "second-password"]))
    assert sorted(r.status_code for r in responses) == [201, 409]
    monkeypatch.setattr(service, "password_hash", original_hash)
    winner = next(i for i, response in enumerate(responses) if response.status_code == 201)
    with TestClient(service.app) as client:
        for index, password in enumerate(["first-password", "second-password"]):
            response = client.post("/api/v1/auth/login", json={"username": "same-customer", "password": password})
            assert response.status_code == (200 if index == winner else 401)


@pytest.mark.parametrize("newer_status", ["PREPARING", "COMPLETED", "CANCELLED"])
def test_slow_reconciliation_cannot_overwrite_newer_order_state(load_service, monkeypatch, newer_status):
    service = load_service("services/order_service/app/main.py")
    order = {"id": "reconcile-order", "user_id": "customer", "table_number": 1,
             "items": [], "total_amount": 75000, "status": "PAYMENT_UNKNOWN",
             "payment_tx_id": "test-transaction", "correlation_id": "test"}
    service.save_order(order)

    async def delayed_dependencies(request, url, method="POST", body=None):
        if url.endswith("/verify"):
            return httpx.Response(200, json={"status": "SUCCESS"})
        # Another reconciliation finishes while this request is waiting for
        # inventory, then the kitchen or customer advances the order.
        with service.db.begin() as connection:
            current = read(connection, "order:" + order["id"])
            current["status"] = newer_status
            write(connection, "order:" + order["id"], current)
        return httpx.Response(200, json={"status": "CONFIRMED"})

    monkeypatch.setattr(service, "call", delayed_dependencies)
    with TestClient(service.app) as client:
        response = client.post("/api/v1/orders/reconcile-order/reconcile", headers=authorization("customer"))
    assert response.status_code == 200
    assert response.json()["status"] == newer_status
    with service.db.connect() as connection:
        assert read(connection, "order:" + order["id"])["status"] == newer_status
