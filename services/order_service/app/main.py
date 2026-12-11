import asyncio
import hashlib
import json
import os
import uuid
from typing import Literal

import httpx
from fastapi import HTTPException, Request, Path
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError

from services.common.runtime import app, database, read, write, all_records, user, headers


class Line(BaseModel):
    item_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=100)


class CreateOrder(BaseModel):
    table_number: int = Field(gt=0, le=100)
    items: list[Line] = Field(min_length=1, max_length=50)


class Status(BaseModel):
    status: str


class TableStatus(BaseModel):
    status: Literal['EMPTY', 'OCCUPIED']


app = app("Order Orchestrator")
db = database("order")
INVENTORY = os.getenv("INVENTORY_URL", "http://localhost:8001")
PAYMENT = os.getenv("PAYMENT_URL", "http://localhost:8003")
GATEWAY = os.getenv("GATEWAY_URL", "http://localhost:8004")
RECOVERABLE = {"PENDING", "INVENTORY_UNKNOWN", "PAYMENT_UNKNOWN", "COMPENSATION_PENDING"}


def table_state(connection, number, identity, orders=None):
    state = read(connection, f'table:{number}') or {}
    released = set(state.get('released_order_ids', []))
    orders = all_records(connection, 'order:') if orders is None else orders
    current = [o for o in orders if o['table_number'] == number
               and o['id'] not in released and o['status'] != 'CANCELLED']
    occupied = bool(state.get('occupied') or current)
    own = bool(current) and all(o['user_id'] == identity['user_id'] for o in current)
    return {'number': number, 'status': 'OCCUPIED' if occupied else 'EMPTY',
            'can_order': not occupied or own, 'is_yours': own,
            'active_orders': sum(o['status'] != 'COMPLETED' for o in current),
            'can_release': occupied and all(o['status'] == 'COMPLETED' for o in current)}


def lock_table(connection, number):
    # The table record serializes arrivals and staff updates in the same transaction.
    connection.execute(text('INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO NOTHING'),
                       {'id': f'table:{number}', 'data': '{}'})
    connection.execute(text('UPDATE records SET data=data WHERE id=:id'), {'id': f'table:{number}'})


@app.get('/api/v1/tables')
def tables(request: Request):
    identity = user(request)
    with db.connect() as connection:
        current_orders = all_records(connection, 'order:')
        return [table_state(connection, number, identity, current_orders) for number in range(1, 101)]


@app.patch('/api/v1/tables/{number}')
def update_table(body: TableStatus, request: Request, number: int = Path(ge=1, le=100)):
    identity = user(request, 'KITCHEN')
    with db.begin() as connection:
        lock_table(connection, number)
        current = table_state(connection, number, identity)
        state = read(connection, f'table:{number}')
        if body.status == 'EMPTY':
            if current['active_orders']:
                raise HTTPException(409, 'Table has unfinished orders')
            state['released_order_ids'] = [o['id'] for o in all_records(connection, 'order:')
                                           if o['table_number'] == number]
        state['occupied'] = body.status == 'OCCUPIED'
        write(connection, f'table:{number}', state)
        return table_state(connection, number, identity)


async def call(request, url, method="POST", body=None):
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            return await client.request(method, url, json=body, headers=headers(request))
    except httpx.TimeoutException:
        raise HTTPException(504, "Dependent service timed out; check the order before retrying")
    except httpx.RequestError:
        raise HTTPException(503, "Dependent service unavailable; retry safely with the same key")


def save_order(order):
    with db.begin() as connection:
        write(connection, "order:" + order["id"], order)


def owned(connection, oid, identity):
    order = read(connection, "order:" + oid)
    if not order:
        raise HTTPException(404, "Order not found")
    if identity["role"] != "KITCHEN" and order["user_id"] != identity["user_id"]:
        raise HTTPException(403, "Not your order")
    return order


def checkpoint(order, **changes):
    """An unresolved response must never rewind a kitchen/cancellation update."""
    with db.begin() as connection:
        connection.execute(text("UPDATE records SET data=data WHERE id=:id"), {"id": "order:" + order["id"]})
        current = read(connection, "order:" + order["id"])
        if current["status"] in RECOVERABLE:
            current.update(changes)
            write(connection, "order:" + current["id"], current)
        return current


def unknown(order, stage, reason):
    state = "INVENTORY_UNKNOWN" if stage == "RESERVING" else (
        "COMPENSATION_PENDING" if stage == "RELEASING_INVENTORY" else "PAYMENT_UNKNOWN")
    return checkpoint(order, status=state, workflow_step=stage, reason=reason)


def response_data(response):
    try:
        result = response.json()
        if not isinstance(result, dict):
            raise ValueError("Expected an object")
        return result
    except (ValueError, TypeError):
        raise HTTPException(502, "Dependent service returned an invalid response")


async def finish_inventory(request, order, payment_status):
    target = "confirm" if payment_status == "SUCCESS" else "release"
    step = "CONFIRMING_INVENTORY" if target == "confirm" else "RELEASING_INVENTORY"
    order = checkpoint(order, workflow_step=step)
    if order["status"] not in RECOVERABLE:
        return order
    try:
        response = await call(request, INVENTORY + "/api/v1/inventory/" + target,
                              body={"order_id": order["id"], "reason": "PAYMENT_FAILED" if target == "release" else ""})
        if not response.is_success:
            return unknown(order, step, "Inventory reconciliation pending")
    except HTTPException as error:
        return unknown(order, step, str(error.detail))
    return checkpoint(order, status="CONFIRMED" if target == "confirm" else "CANCELLED",
                      workflow_step="COMPLETE", reason="" if target == "confirm" else "PAYMENT_FAILED")


async def charge_once(request, order):
    """Payment durably claims order_id before any gateway call, including retries."""
    order = checkpoint(order, status="PAYMENT_UNKNOWN", workflow_step="PAYMENT_REQUESTED")
    if order["status"] not in RECOVERABLE:
        return order
    try:
        response = await call(request, PAYMENT + "/api/v1/payments/charge",
                              body={"order_id": order["id"], "amount": order["total_amount"]})
        transaction = response_data(response)
        txid = transaction.get("tx_id")
        if txid:
            order = checkpoint(order, payment_tx_id=txid)
        if response.status_code == 402 and transaction.get("status") == "FAILED":
            return await finish_inventory(request, order, "FAILED")
        if response.is_success and transaction.get("status") == "SUCCESS" and txid:
            return await finish_inventory(request, order, "SUCCESS")
        return unknown(order, "PAYMENT_REQUESTED", "Payment result is not yet known; reconcile before retrying")
    except HTTPException as error:
        return unknown(order, "PAYMENT_REQUESTED", str(error.detail))


async def accept_reservation(request, order, reservation):
    if reservation.get("status", "RESERVED") == "RELEASED":
        return checkpoint(order, status="CANCELLED", workflow_step="COMPLETE", reason="RESERVATION_RELEASED")
    if not isinstance(reservation.get("total_amount"), int) or reservation["total_amount"] <= 0 or not reservation.get("items"):
        return unknown(order, "RESERVING", "Inventory returned an invalid reservation")
    order = checkpoint(order, total_amount=reservation["total_amount"], items=reservation["items"],
                       status="PENDING", workflow_step="STOCK_RESERVED")
    if order["status"] not in RECOVERABLE:
        return order
    return await charge_once(request, order)


async def reserve_and_continue(request, order):
    requested = order.get("requested_items")
    if not requested:
        return unknown(order, "RESERVING", "Original order items unavailable; manual review required")
    order = checkpoint(order, workflow_step="RESERVING")
    if order["status"] not in RECOVERABLE:
        return order
    try:
        response = await call(request, INVENTORY + "/api/v1/inventory/reserve",
                              body={"order_id": order["id"], "items": requested})
        if response.status_code == 409:
            return checkpoint(order, status="CANCELLED", workflow_step="COMPLETE", reason="OUT_OF_STOCK")
        if not response.is_success:
            return unknown(order, "RESERVING", "Inventory service unavailable; reservation result must be checked")
        return await accept_reservation(request, order, response_data(response))
    except HTTPException as error:
        return unknown(order, "RESERVING", str(error.detail))


async def recover(request, order):
    if order["status"] not in RECOVERABLE:
        return order
    if order["status"] == "INVENTORY_UNKNOWN" or order.get("workflow_step") == "RESERVING":
        try:
            response = await call(request, INVENTORY + "/api/v1/inventory/reservations/" + order["id"], method="GET")
            if response.status_code == 404:
                # Reuse the original key/payload even if a delayed reserve arrives later.
                return await reserve_and_continue(request, order)
            if not response.is_success:
                return unknown(order, "RESERVING", "Inventory lookup unavailable")
            return await accept_reservation(request, order, response_data(response))
        except HTTPException as error:
            return unknown(order, "RESERVING", str(error.detail))
    try:
        if order.get("payment_tx_id"):
            lookup = PAYMENT + "/api/v1/payments/transactions/" + order["payment_tx_id"] + "/verify"
        else:
            lookup = PAYMENT + "/api/v1/payments/orders/" + order["id"] + "/verify"
        response = await call(request, lookup, method="GET")
        if response.status_code == 404 and not order.get("payment_tx_id") and order.get("requested_items") and order["total_amount"] > 0:
            # Query first, then only replay the same idempotent order_id operation.
            return await charge_once(request, order)
        if not response.is_success:
            return unknown(order, "PAYMENT_REQUESTED", "Reconciliation unavailable")
        transaction = response_data(response)
        if transaction.get("tx_id"):
            order = checkpoint(order, payment_tx_id=transaction["tx_id"])
        if transaction.get("status") in ("SUCCESS", "FAILED"):
            return await finish_inventory(request, order, transaction["status"])
        return unknown(order, "PAYMENT_REQUESTED", "Payment result is not yet known; reconcile before retrying")
    except HTTPException as error:
        return unknown(order, "PAYMENT_REQUESTED", str(error.detail))


@app.post("/api/v1/orders", status_code=201)
async def create(body: CreateOrder, request: Request):
    identity = user(request, "CUSTOMER")
    key = request.headers.get("X-Idempotency-Key", "")
    if not key or len(key) > 128:
        raise HTTPException(400, "X-Idempotency-Key required (max 128 characters)")
    payload = hashlib.sha256(json.dumps(body.model_dump(), sort_keys=True).encode()).hexdigest()
    scoped = "idem:v2:" + hashlib.sha256(json.dumps([identity["user_id"], key]).encode()).hexdigest()
    oid = str(uuid.uuid4())
    order = {"id": oid, "user_id": identity["user_id"], "table_number": body.table_number,
             "items": [], "requested_items": [item.model_dump() for item in body.items],
             "total_amount": 0, "status": "PENDING", "payment_tx_id": None,
             "correlation_id": request.state.cid, "workflow_step": "RESERVING"}
    with db.begin() as connection:
        if not read(connection, scoped):
            legacy = read(connection, "idem:" + identity["user_id"] + ":" + key)
            if legacy:
                previous = read(connection, "order:" + legacy["order_id"])
                if not previous:
                    raise HTTPException(409, "Order processing; retry with same key")
                if previous["user_id"] == identity["user_id"]:
                    connection.execute(text("INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO NOTHING"),
                                       {"id": scoped, "data": json.dumps(legacy)})
    try:
        with db.begin() as connection:
            connection.execute(text("INSERT INTO records(id,data) VALUES (:id,:data)"),
                               {"id": scoped, "data": json.dumps({"hash": payload, "order_id": oid, "response": None})})
            lock_table(connection, body.table_number)
            if not table_state(connection, body.table_number, identity)['can_order']:
                raise HTTPException(409, 'Table is occupied')
            # Recovery input and the idempotency claim commit together.
            write(connection, "order:" + oid, order)
    except IntegrityError:
        for attempt in range(150):
            with db.connect() as connection:
                entry = read(connection, scoped)
            if entry["hash"] != payload:
                raise HTTPException(409, "Idempotency key reused with different payload")
            if entry["response"]:
                if entry["response"].get("status") in RECOVERABLE:
                    with db.connect() as connection:
                        current = read(connection, "order:" + entry["order_id"])
                    return JSONResponse(await recover(request, current), status_code=200)
                return JSONResponse(entry["response"], status_code=entry.get("response_status", 200))
            await asyncio.sleep(.1)
        with db.connect() as connection:
            current = read(connection, "order:" + entry["order_id"])
        if current and current["status"] in RECOVERABLE:
            return JSONResponse(await recover(request, current), status_code=200)
        raise HTTPException(409, "Order processing; retry with same key")
    order = await reserve_and_continue(request, order)
    if order["status"] == "CANCELLED" and order.get("reason") == "OUT_OF_STOCK":
        with db.begin() as connection:
            write(connection, scoped, {"hash": payload, "order_id": oid, "response": {"detail": "Stock unavailable"}, "response_status": 409})
        raise HTTPException(409, "Stock unavailable")
    with db.begin() as connection:
        write(connection, scoped, {"hash": payload, "order_id": oid, "response": order})
    if order["status"] == "CONFIRMED":
        try:
            await call(request, GATEWAY + "/notifications", body={"order_id": oid})
        except HTTPException:
            pass
    return order


@app.get("/api/v1/orders")
def orders(request: Request):
    identity = user(request)
    with db.connect() as connection:
        return [order for order in all_records(connection, "order:")
                if identity["role"] == "KITCHEN" or order["user_id"] == identity["user_id"]]


@app.get("/api/v1/orders/{oid}")
def get_order(oid: str, request: Request):
    with db.connect() as connection:
        return owned(connection, oid, user(request))


@app.patch("/api/v1/orders/{oid}/status")
def status(oid: str, body: Status, request: Request):
    identity = user(request, "KITCHEN")
    with db.begin() as connection:
        connection.execute(text("UPDATE records SET data=data WHERE id=:id"), {"id": "order:" + oid})
        order = owned(connection, oid, identity)
        if (order["status"], body.status) not in [("CONFIRMED", "PREPARING"), ("PREPARING", "COMPLETED")]:
            raise HTTPException(400, "Invalid transition")
        order["status"] = body.status
        write(connection, "order:" + oid, order)
        return order


@app.post("/api/v1/orders/{oid}/cancel")
async def cancel(oid: str, request: Request):
    identity = user(request, "CUSTOMER")
    with db.begin() as connection:
        connection.execute(text("UPDATE records SET data=data WHERE id=:id"), {"id": "order:" + oid})
        order = owned(connection, oid, identity)
        if order["status"] == "CANCELLED":
            return order
        if order["status"] not in ("CONFIRMED", "CANCELLING"):
            raise HTTPException(400, "Cannot cancel this order")
        order["status"] = "CANCELLING"
        write(connection, "order:" + oid, order)
    response = await call(request, INVENTORY + "/api/v1/inventory/release", body={"order_id": oid, "reason": "CUSTOMER_CANCELLED"})
    if not response.is_success:
        raise HTTPException(503, "Release pending; retry cancellation")
    with db.begin() as connection:
        connection.execute(text("UPDATE records SET data=data WHERE id=:id"), {"id": "order:" + oid})
        current = owned(connection, oid, identity)
        if current["status"] == "CANCELLING":
            current.update(status="CANCELLED", workflow_step="COMPLETE")
            write(connection, "order:" + oid, current)
        return current


@app.post("/api/v1/orders/{oid}/reconcile")
async def reconcile(oid: str, request: Request):
    with db.connect() as connection:
        order = owned(connection, oid, user(request, "CUSTOMER"))
    return await recover(request, order)


from services.common.contracts import install_contract
install_contract(app, "order")
