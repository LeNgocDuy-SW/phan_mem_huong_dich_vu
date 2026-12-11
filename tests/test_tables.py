"""Table occupancy is shared and persists independently of kitchen completion."""
import concurrent.futures
import pytest
from fastapi.testclient import TestClient
from test_backend_regressions import load_service, authorization, successful_dependencies, ORDER_BODY


@pytest.fixture
def room(load_service, monkeypatch):
    service = load_service('services/order_service/app/main.py')
    monkeypatch.setattr(service, 'call', successful_dependencies)
    return service


def test_tables_are_authenticated_shared_and_private(room):
    with TestClient(room.app) as client:
        assert client.get('/api/v1/tables').status_code == 401
        tables = client.get('/api/v1/tables', headers=authorization('a')).json()
        assert len(tables) == 100
        assert all(t['status'] == 'EMPTY' for t in tables)
        first = client.post('/api/v1/orders', json=ORDER_BODY, headers={**authorization('a'), 'X-Idempotency-Key': 'first'})
        assert first.status_code == 201
        own = client.get('/api/v1/tables', headers=authorization('a')).json()[0]
        other = client.get('/api/v1/tables', headers=authorization('b')).json()[0]
        assert own['status'] == other['status'] == 'OCCUPIED'
        assert own['can_order'] and own['is_yours']
        assert not other['can_order'] and not other['is_yours']
        assert set(other) == {'number', 'status', 'can_order', 'is_yours', 'active_orders', 'can_release'}
        headers = {**authorization('b'), 'X-Idempotency-Key': 'arrival'}
        assert client.post('/api/v1/orders', json=ORDER_BODY, headers=headers).status_code == 409
        assert client.patch('/api/v1/tables/1', json={'status': 'EMPTY'}, headers=authorization('a')).status_code == 403
        kitchen = authorization('staff', 'KITCHEN')
        assert client.patch('/api/v1/tables/1', json={'status': 'EMPTY'}, headers=kitchen).status_code == 409
        oid = first.json()['id']
        for status in ['PREPARING', 'COMPLETED']:
            assert client.patch(f'/api/v1/orders/{oid}/status', json={'status': status}, headers=kitchen).status_code == 200
        complete = client.get('/api/v1/tables', headers=kitchen).json()[0]
        assert complete['status'] == 'OCCUPIED' and complete['can_release']
        assert client.patch('/api/v1/tables/1', json={'status': 'EMPTY'}, headers=kitchen).json()['status'] == 'EMPTY'
        # A rejected arrival did not claim its idempotency key or create an order.
        assert client.post('/api/v1/orders', json=ORDER_BODY, headers=headers).status_code == 201
        assert len(client.get('/api/v1/orders', headers=authorization('b')).json()) == 1


def test_staff_updates_persist_and_validate(room):
    kitchen = authorization('staff', 'KITCHEN')
    with TestClient(room.app) as client:
        assert client.patch('/api/v1/tables/2', json={'status': 'OCCUPIED'}, headers=kitchen).json()['status'] == 'OCCUPIED'
    with TestClient(room.app) as client:
        assert client.get('/api/v1/tables', headers=kitchen).json()[1]['status'] == 'OCCUPIED'
        assert client.patch('/api/v1/tables/2', json={'status': 'EMPTY'}, headers=kitchen).json()['status'] == 'EMPTY'
        for number, body in [(0, {'status': 'EMPTY'}), (101, {'status': 'EMPTY'}), (1, {'status': 'INVALID'})]:
            assert client.patch(f'/api/v1/tables/{number}', json=body, headers=kitchen).status_code == 422


def test_parallel_customers_cannot_take_same_table(room):
    with TestClient(room.app) as client:
        def arrive(name):
            return client.post('/api/v1/orders', json=ORDER_BODY, headers={**authorization(name), 'X-Idempotency-Key': name})
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            responses = list(pool.map(arrive, ['a', 'b']))
        assert sorted(r.status_code for r in responses) == [201, 409]


@pytest.mark.parametrize('status', ['PENDING', 'PAYMENT_UNKNOWN', 'INVENTORY_UNKNOWN', 'COMPENSATION_PENDING', 'CANCELLING'])
def test_unresolved_orders_keep_tables_in_use(room, status):
    room.save_order({'id': 'pending', 'user_id': 'a', 'table_number': 1, 'status': status, 'items': [], 'total_amount': 0})
    with TestClient(room.app) as client:
        table = client.get('/api/v1/tables', headers=authorization('a')).json()[0]
        assert table['status'] == 'OCCUPIED' and not table['can_release']
        assert client.patch('/api/v1/tables/1', json={'status': 'EMPTY'}, headers=authorization('k', 'KITCHEN')).status_code == 409


def test_cancelled_order_frees_automatic_table(room):
    room.save_order({'id': 'cancelled', 'user_id': 'a', 'table_number': 1, 'status': 'CANCELLED', 'items': [], 'total_amount': 0})
    with TestClient(room.app) as client:
        assert client.get('/api/v1/tables', headers=authorization('b')).json()[0]['status'] == 'EMPTY'
