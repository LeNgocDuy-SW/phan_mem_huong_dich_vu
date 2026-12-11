"""Contract completeness checks against actual routes, using disposable data."""
import importlib.util
from datetime import datetime, timedelta, timezone
from pathlib import Path
import shutil
import uuid

import httpx
import jwt
from fastapi import FastAPI
from fastapi.openapi.models import OpenAPI
from fastapi.testclient import TestClient
import pytest

from services.common.contracts import (
    CONTRACTS, GatewayResult, LoginResponse, MenuItemResult, OrderResult,
    PaymentTransactionResult, PublicUser, ReservationResult, install_contract,
)
from services.common.runtime import ENGINE_NAMES, INTERNAL, SECRET


ROOT = Path(__file__).resolve().parents[1]
SERVICES = {
    "auth": "services/auth_service/app/main.py",
    "inventory": "services/inventory_service/app/main.py",
    "order": "services/order_service/app/main.py",
    "payment": "services/payment_service/app/main.py",
    "gateway": "services/mock_gateway/main.py",
}


def test_unknown_route_contract_failure_is_not_cached_as_a_valid_document():
    app = FastAPI()

    @app.get("/undocumented")
    def undocumented():
        return {"status": "new"}

    install_contract(app, "auth")
    for _ in range(2):
        with pytest.raises(RuntimeError, match="Missing published contract"):
            app.openapi()
        assert app.openapi_schema is None


@pytest.fixture(params=SERVICES)
def service(request, monkeypatch):
    directory = ROOT / ".runtime" / ("contract-" + uuid.uuid4().hex)
    directory.mkdir(parents=True)
    name = request.param
    monkeypatch.setenv("DATABASE_URL", "sqlite:///" + (directory / "private.db").as_posix())
    spec = importlib.util.spec_from_file_location("contract_" + uuid.uuid4().hex, ROOT / SERVICES[name])
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    install_contract(module.app, name)
    try:
        yield name, module
    finally:
        ENGINE_NAMES.pop(module.db, None)
        module.db.dispose()
        shutil.rmtree(directory)


def resolve(schema, value):
    """Verify that every local schema reference resolves in the actual document."""
    if isinstance(value, list):
        for item in value:
            resolve(schema, item)
    elif isinstance(value, dict):
        if "$ref" in value:
            target = schema
            assert value["$ref"].startswith("#/")
            for key in value["$ref"][2:].split("/"):
                target = target[key]
        for item in value.values():
            resolve(schema, item)


def test_all_published_routes_have_valid_response_and_access_contracts(service):
    name, module = service
    with TestClient(module.app) as client:
        response = client.get("/openapi.json")
        assert response.status_code == 200
        schema = response.json()
        OpenAPI.model_validate(schema)
        resolve(schema, schema)
        for (path, method), expected in CONTRACTS[name].items():
            assert path in schema["paths"], (name, path)
            operation = schema["paths"][path][method]
            actual = operation["responses"][expected["code"]]["content"]["application/json"]["schema"]
            assert actual, (path, method, "empty output schema")
            assert operation["description"] or operation["summary"]
            assert operation["security"] == ([{expected["auth"]: []}] if expected["auth"] else [])
            assert set(expected["errors"]).issubset(operation["responses"])
            if expected["role"]:
                assert operation["x-required-role"] == expected["role"]
            assert "X-Correlation-ID" in {p["name"] for p in operation["parameters"]}
            for code, details in operation["responses"].items():
                assert details["content"]["application/json"]["schema"], (path, code)
                assert "X-Correlation-ID" in details["headers"]


def test_contract_installation_preserves_health_and_is_idempotent(service):
    name, module = service
    install_contract(module.app, name)
    with TestClient(module.app) as client:
        first = client.get("/openapi.json").json()
        second = client.get("/openapi.json").json()
        assert first == second
        for path_item in second["paths"].values():
            for method, operation in path_item.items():
                if method not in {"get", "post", "patch"}:
                    continue
                keys = [(parameter["in"], parameter["name"]) for parameter in operation["parameters"]]
                assert len(keys) == len(set(keys))
        response = client.get("/health", headers={"X-Correlation-ID": "contract-health"})
        assert response.status_code == 200
        assert response.json() == {"status": "ok"}
        assert response.headers["X-Correlation-ID"] == "contract-health"


def test_header_constraints_and_transaction_errors_match_runtime_contracts(service):
    name, module = service
    schema = module.app.openapi()
    if name == "order":
        operation = schema["paths"]["/api/v1/orders"]["post"]
        headers = {item["name"]: item for item in operation["parameters"] if item["in"] == "header"}
        key = headers["X-Idempotency-Key"]
        assert key["required"]
        assert key["schema"] == {"type": "string", "minLength": 1, "maxLength": 128}
        assert headers["X-Mock-Mode"]["schema"]["enum"] == ["NORMAL", "FAIL", "TIMEOUT"]
        assert {"200", "201", "400", "401", "403", "409", "422"}.issubset(operation["responses"])
        assert schema["components"]["schemas"]["OrderResult"]["properties"]["status"]["enum"]
        with TestClient(module.app) as client:
            # Publishing security metadata must not bypass the real guard.
            unauthorized = client.post("/api/v1/orders", json={
                "table_number": 1, "items": [{"item_id": 1, "quantity": 1}],
            })
            assert unauthorized.status_code == 401
    elif name == "payment":
        operation = schema["paths"]["/api/v1/payments/charge"]["post"]
        for code in ("200", "402", "504"):
            assert operation["responses"][code]["content"]["application/json"]["schema"] == {
                "$ref": "#/components/schemas/PaymentTransactionResult"}
    elif name == "auth":
        assert schema["paths"]["/api/v1/auth/verify"]["get"]["security"] == [{"BearerAuth": []}]
        assert "user_id" not in schema["components"]["schemas"]["LoginResponse"]["required"]
        assert "password_hash" not in schema["components"]["schemas"]["PublicUser"]["properties"]
    elif name == "gateway":
        assert schema["paths"]["/charge"]["post"]["responses"]["402"]["content"]["application/json"]["schema"] == {
            "$ref": "#/components/schemas/ErrorDetail"}
    else:
        assert schema["paths"]["/api/v1/inventory/reservations/{order_id}"]["get"]["security"] == [{"InternalToken": []}]


def test_documented_output_models_match_real_service_responses(service, monkeypatch):
    """Check declared fields against actual output, not only copied metadata."""
    name, module = service
    internal_headers = {"X-Internal-Token": INTERNAL}
    with TestClient(module.app) as client:
        if name == "auth":
            response = client.post("/api/v1/auth/login", json={"username": "customer1", "password": "123"})
            assert response.status_code == 200
            LoginResponse.model_validate(response.json())
            profile = client.get("/api/v1/auth/me", headers={"Authorization": "Bearer " + response.json()["access_token"]})
            PublicUser.model_validate(profile.json())
        elif name == "inventory":
            menu = client.get("/api/v1/menu")
            assert len(menu.json()) == 6
            for item in menu.json():
                MenuItemResult.model_validate(item)
            reserved = client.post("/api/v1/inventory/reserve", headers=internal_headers, json={
                "order_id": "contract-reservation", "items": [{"item_id": 1, "quantity": 1}],
            })
            assert reserved.status_code == 200
            ReservationResult.model_validate(reserved.json())
            queried = client.get("/api/v1/inventory/reservations/contract-reservation", headers=internal_headers)
            assert queried.status_code == 200
            ReservationResult.model_validate(queried.json())
        elif name == "order":
            async def dependencies(request, url, method="POST", body=None):
                if url.endswith("/reserve"):
                    return httpx.Response(200, json={"status": "RESERVED", "total_amount": 75000, "items": [
                        {"item_id": 1, "quantity": 1, "item_name": "Phở bò", "unit_price": 75000}], "quantities": {"1": 1}})
                if url.endswith("/charge"):
                    return httpx.Response(200, json={"tx_id": "contract-tx", "status": "SUCCESS"})
                return httpx.Response(200, json={"status": "CONFIRMED"})
            monkeypatch.setattr(module, "call", dependencies)
            token = jwt.encode({"user_id": "contract-customer", "role": "CUSTOMER",
                                "exp": datetime.now(timezone.utc) + timedelta(minutes=5)}, SECRET, algorithm="HS256")
            response = client.post("/api/v1/orders", headers={"Authorization": "Bearer " + token,
                "X-Idempotency-Key": "contract-create"}, json={"table_number": 1, "items": [{"item_id": 1, "quantity": 1}]})
            assert response.status_code == 201
            assert response.json()["status"] == "CONFIRMED"
            OrderResult.model_validate(response.json())
        elif name == "payment":
            class GatewayClient:
                def __init__(self, **kwargs):
                    pass
                async def __aenter__(self):
                    return self
                async def __aexit__(self, *args):
                    pass
                async def post(self, *args, **kwargs):
                    return httpx.Response(200, json={"gateway_ref_id": "contract-ref", "status": "SUCCESS"})
            monkeypatch.setattr(module.httpx, "AsyncClient", GatewayClient)
            response = client.post("/api/v1/payments/charge", headers=internal_headers,
                                   json={"order_id": "contract-order", "amount": 75000})
            assert response.status_code == 200
            PaymentTransactionResult.model_validate(response.json())
            lookup = client.get("/api/v1/payments/orders/contract-order/verify", headers=internal_headers)
            assert lookup.status_code == 200
            PaymentTransactionResult.model_validate(lookup.json())
        else:
            response = client.post("/charge", headers=internal_headers, json={"tx_id": "contract-tx", "amount": 75000})
            assert response.status_code == 200
            GatewayResult.model_validate(response.json())
