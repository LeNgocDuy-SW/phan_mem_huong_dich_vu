import concurrent.futures,time,uuid,os
import httpx,pytest
BASE=os.getenv("TEST_HOST","http://localhost")
INTERNAL={"X-Internal-Token":os.getenv("INTERNAL_TOKEN","local-internal-token")}
def url(port,path):return f"{BASE}:{port}/api/v1{path}"
def login(name="customer1"):
    r=httpx.post(url(8000,"/auth/login"),json={"username":name,"password":"123"});r.raise_for_status();return {"Authorization":"Bearer "+r.json()["access_token"]}
@pytest.fixture(scope="module")
def customer():return login()
@pytest.fixture(scope="module")
def kitchen():return login("kitchen1")
def create(customer,mode="NORMAL",key=None,qty=1):
    return httpx.post(url(8002,"/orders"),headers={**customer,"X-Idempotency-Key":key or str(uuid.uuid4()),"X-Mock-Mode":mode},json={"table_number":1,"items":[{"item_id":1,"quantity":qty}]},timeout=25)
def test_invalid_login():assert httpx.post(url(8000,"/auth/login"),json={"username":"customer1","password":"bad"}).status_code==401
def test_missing_auth():assert httpx.get(url(8002,"/orders")).status_code==401
def test_rbac(customer):assert httpx.patch(url(8001,"/menu/1/stock"),headers=customer,json={"available_quantity":20}).status_code==403
def test_internal_guard():assert httpx.post(url(8001,"/inventory/release"),json={"order_id":"x"}).status_code==403
def test_stock(kitchen):assert httpx.patch(url(8001,"/menu/1/stock"),headers=kitchen,json={"available_quantity":100}).status_code==200
def test_validation(customer):assert create(customer,qty=-1).status_code==422
def test_idempotency_concurrent(customer):
    key=str(uuid.uuid4())
    with concurrent.futures.ThreadPoolExecutor(2) as pool:r=list(pool.map(lambda _:create(customer,key=key),range(2)))
    assert sorted(x.status_code for x in r)==[200,201]
    assert r[0].json()["id"]==r[1].json()["id"]
    assert create(customer,key=key,qty=2).status_code==409
def test_failed_compensates(customer):
    before=httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]
    r=create(customer,"FAIL");assert r.json()["status"]=="CANCELLED"
    assert httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]==before
def test_timeout_reconcile(customer):
    before=httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]
    o=create(customer,"TIMEOUT").json();assert o["status"]=="PAYMENT_UNKNOWN"
    assert httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]==before-1
    time.sleep(1.3)
    r=httpx.post(url(8002,f"/orders/{o['id']}/reconcile"),headers=customer,timeout=10)
    assert r.json()["status"]=="CONFIRMED"
def test_kitchen_lifecycle(customer,kitchen):
    o=create(customer).json();path=url(8002,f"/orders/{o['id']}")
    assert httpx.patch(path+"/status",headers=kitchen,json={"status":"PREPARING"}).status_code==200
    assert httpx.post(path+"/cancel",headers=customer).status_code==400
    assert httpx.patch(path+"/status",headers=kitchen,json={"status":"COMPLETED"}).status_code==200
def test_cancel_idempotent(customer):
    o=create(customer).json();path=url(8002,f"/orders/{o['id']}/cancel")
    assert httpx.post(path,headers=customer).json()["status"]=="CANCELLED"
    assert httpx.post(path,headers=customer).json()["status"]=="CANCELLED"
def test_last_portion_concurrency(kitchen):
    httpx.patch(url(8001,"/menu/6/stock"),headers=kitchen,json={"available_quantity":1})
    def reserve(_):return httpx.post(url(8001,"/inventory/reserve"),headers=INTERNAL,json={"order_id":str(uuid.uuid4()),"items":[{"item_id":6,"quantity":1}]},timeout=20)
    with concurrent.futures.ThreadPoolExecutor(10) as pool:results=list(pool.map(reserve,range(10)))
    assert sum(r.status_code==200 for r in results)==1
    assert sum(r.status_code==409 for r in results)==9
def test_correlation(customer):
    r=httpx.get(url(8002,"/orders"),headers={**customer,"X-Correlation-ID":"test-trace"});assert r.headers["X-Correlation-ID"]=="test-trace"
def test_ownership(customer):
    name="test"+uuid.uuid4().hex[:12]
    httpx.post(url(8000,"/auth/register"),json={"username":name,"password":"123","full_name":"Test"})
    other=login(name);o=create(customer).json()
    assert httpx.get(url(8002,f"/orders/{o['id']}"),headers=other).status_code==403

def test_reserve_atomic_rollback():
    before=httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]
    r=httpx.post(url(8001,"/inventory/reserve"),headers=INTERNAL,json={"order_id":str(uuid.uuid4()),"items":[{"item_id":1,"quantity":1},{"item_id":99999,"quantity":1}]})
    assert r.status_code==409
    assert httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]==before

def test_reservation_replay_and_release_once():
    oid=str(uuid.uuid4());before=httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]
    body={"order_id":oid,"items":[{"item_id":1,"quantity":1}]}
    with concurrent.futures.ThreadPoolExecutor(2) as pool:rs=list(pool.map(lambda _:httpx.post(url(8001,"/inventory/reserve"),headers=INTERNAL,json=body),range(2)))
    assert all(r.status_code==200 for r in rs)
    assert httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]==before-1
    with concurrent.futures.ThreadPoolExecutor(2) as pool:rs=list(pool.map(lambda _:httpx.post(url(8001,"/inventory/release"),headers=INTERNAL,json={"order_id":oid}),range(2)))
    assert all(r.status_code==200 for r in rs)
    assert httpx.get(url(8001,"/menu")).json()[0]["available_quantity"]==before
