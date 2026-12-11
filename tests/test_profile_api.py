"""Authenticated profile/password API tests with disposable SQLite databases."""

import concurrent.futures
from datetime import datetime,timedelta,timezone
import importlib.util
from pathlib import Path
import shutil
import threading
import uuid

from fastapi.testclient import TestClient
import jwt
import pytest
from sqlalchemy import text

from services.common.runtime import ENGINE_NAMES,SECRET,read


@pytest.fixture
def auth_service(monkeypatch):
    root=Path(__file__).resolve().parents[1]
    temporary=root/".runtime"/("profile-test-"+uuid.uuid4().hex)
    temporary.mkdir(parents=True)
    monkeypatch.setenv("DATABASE_URL",f"sqlite:///{(temporary/'auth.db').as_posix()}")
    modules=[]

    def load():
        spec=importlib.util.spec_from_file_location("profile_"+uuid.uuid4().hex,root/"services/auth_service/app/main.py")
        module=importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        modules.append(module)
        return module

    service=load()
    service.reload_for_test=load
    yield service
    for module in modules:
        ENGINE_NAMES.pop(module.db,None)
        module.db.dispose()
    shutil.rmtree(temporary)


def login(client,username="customer1",password="123"):
    response=client.post("/api/v1/auth/login",json={"username":username,"password":password})
    assert response.status_code==200
    return {"Authorization":"Bearer "+response.json()["access_token"]}


@pytest.mark.parametrize("username,role",[("customer1","CUSTOMER"),("kitchen1","KITCHEN")])
def test_profile_returns_only_public_own_account(auth_service,username,role):
    with TestClient(auth_service.app) as client:
        response=client.post("/api/v1/auth/login",json={"username":username,"password":"123"})
        data=response.json()
        profile={"user_id":username,"username":username,"full_name":username,"role":role}
        assert data["user"]==profile
        assert data["role"]==role and data["token_type"]=="bearer"
        assert data["username"]==username and data["full_name"]==username
        response=client.get("/api/v1/auth/me",headers={"Authorization":"Bearer "+data["access_token"]})
    assert response.status_code==200
    assert response.json()==profile
    assert "password" not in response.text


@pytest.mark.parametrize("method,path,body",[
    ("GET","/api/v1/auth/me",None),
    ("PATCH","/api/v1/auth/me",{"full_name":"Tên mới"}),
    ("POST","/api/v1/auth/password",{"current_password":"123","new_password":"new-password"}),
])
def test_profile_operations_require_authentication(auth_service,method,path,body):
    with TestClient(auth_service.app) as client:
        response=client.request(method,path,json=body)
    assert response.status_code==401


def test_profile_update_trims_name_and_persists_without_affecting_other_user(auth_service):
    with TestClient(auth_service.app) as client:
        headers=login(client)
        response=client.patch("/api/v1/auth/me",headers=headers,json={"full_name":"  Nguyễn An  "})
        assert response.status_code==200
        assert response.json()=={"user_id":"customer1","username":"customer1","full_name":"Nguyễn An","role":"CUSTOMER"}
        assert client.get("/api/v1/auth/me",headers=login(client,"kitchen1")).json()["full_name"]=="kitchen1"
    reloaded=auth_service.reload_for_test()
    with TestClient(reloaded.app) as client:
        assert client.get("/api/v1/auth/me",headers=login(client)).json()["full_name"]=="Nguyễn An"
    with reloaded.db.connect() as connection:
        assert read(connection,"customer1")["full_name"]=="Nguyễn An"
        assert connection.execute(text("SELECT full_name FROM users WHERE id='customer1'")).scalar_one()=="Nguyễn An"


@pytest.mark.parametrize("body",[
    {"full_name":"   "},
    {"full_name":""},
    {"full_name":"a"*101},
    {"full_name":"An","role":"KITCHEN"},
    {"full_name":"An","username":"kitchen1"},
    {"full_name":"An","user_id":"kitchen1"},
])
def test_profile_update_validates_name_and_rejects_identity_or_role_changes(auth_service,body):
    with TestClient(auth_service.app) as client:
        headers=login(client)
        response=client.patch("/api/v1/auth/me",headers=headers,json=body)
        profile=client.get("/api/v1/auth/me",headers=headers).json()
    assert response.status_code==422
    assert profile["full_name"]=="customer1" and profile["role"]=="CUSTOMER"


@pytest.mark.parametrize("current,new,detail",[
    ("incorrect","new-password","Current password is incorrect"),
    ("123","123","New password must differ from current password"),
])
def test_password_rejects_wrong_current_or_unchanged_value(auth_service,current,new,detail):
    with TestClient(auth_service.app) as client:
        response=client.post("/api/v1/auth/password",headers=login(client),json={"current_password":current,"new_password":new})
        assert response.status_code==400 and response.json()=={"detail":detail}
        login(client)


@pytest.mark.parametrize("body",[
    {"current_password":"123","new_password":"12"},
    {"current_password":"123","new_password":"a"*201},
    {"current_password":"12","new_password":"new-password"},
    {"current_password":"a"*201,"new_password":"new-password"},
    {"current_password":"123","new_password":"new-password","user_id":"kitchen1"},
])
def test_password_validates_input(auth_service,body):
    with TestClient(auth_service.app) as client:
        response=client.post("/api/v1/auth/password",headers=login(client),json=body)
    assert response.status_code==422


def test_password_change_persists_without_changing_name_or_other_account(auth_service):
    with TestClient(auth_service.app) as client:
        headers=login(client)
        client.patch("/api/v1/auth/me",headers=headers,json={"full_name":"Nguyễn An"}).raise_for_status()
        response=client.post("/api/v1/auth/password",headers=headers,json={"current_password":"123","new_password":"  mật khẩu mới  "})
        assert response.status_code==200 and response.json()=={"status":"UPDATED"}
        # Passwords are not trimmed, and existing JWTs keep their normal expiry.
        assert client.get("/api/v1/auth/me",headers=headers).json()["full_name"]=="Nguyễn An"
        assert client.post("/api/v1/auth/login",json={"username":"customer1","password":"123"}).status_code==401
        login(client,"customer1","  mật khẩu mới  ")
        login(client,"kitchen1","123")
    reloaded=auth_service.reload_for_test()
    with TestClient(reloaded.app) as client:
        login(client,"customer1","  mật khẩu mới  ")
    with reloaded.db.connect() as connection:
        account=read(connection,"customer1")
        projection=connection.execute(text("SELECT password_hash,full_name FROM users WHERE id='customer1'")).first()
    assert account["full_name"]==projection.full_name=="Nguyễn An"
    assert account["password_hash"]==projection.password_hash
    assert account["password_hash"]!="  mật khẩu mới  "


def test_concurrent_password_changes_only_accept_old_password_once(auth_service):
    with TestClient(auth_service.app) as client:
        headers=login(client)
    barrier=threading.Barrier(2)

    def change(new_password):
        with TestClient(auth_service.app) as client:
            barrier.wait(timeout=10)
            return client.post("/api/v1/auth/password",headers=headers,json={"current_password":"123","new_password":new_password})

    passwords=["first-new-password","second-new-password"]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        responses=list(pool.map(change,passwords))
    assert sorted(response.status_code for response in responses)==[200,400]
    with TestClient(auth_service.app) as client:
        for password,response in zip(passwords,responses):
            result=client.post("/api/v1/auth/login",json={"username":"customer1","password":password})
            assert result.status_code==(200 if response.status_code==200 else 401)


def test_unknown_account_token_cannot_create_profile(auth_service):
    token=jwt.encode({"user_id":"deleted-user","role":"CUSTOMER","exp":datetime.now(timezone.utc)+timedelta(minutes=5)},SECRET,algorithm="HS256")
    headers={"Authorization":"Bearer "+token}
    with TestClient(auth_service.app) as client:
        assert client.get("/api/v1/auth/me",headers=headers).status_code==401
        assert client.patch("/api/v1/auth/me",headers=headers,json={"full_name":"Không tồn tại"}).status_code==401
        assert client.post("/api/v1/auth/password",headers=headers,json={"current_password":"123","new_password":"new-password"}).status_code==401
