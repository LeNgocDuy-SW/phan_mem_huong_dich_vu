from datetime import datetime,timedelta,timezone
import secrets,jwt,json
from fastapi import HTTPException,Request
from pydantic import BaseModel,ConfigDict,Field,field_validator
from sqlalchemy import text
from services.common.runtime import app,database,read,write,password_hash,user,SECRET
app=app("Identity & Auth")
db=database("auth")
with db.begin() as c:
    for name,role in [("customer1","CUSTOMER"),("kitchen1","KITCHEN")]:
        if not read(c,name): write(c,name,{"user_id":name,"username":name,"password_hash":password_hash("123"),"role":role,"full_name":name})
class Credentials(BaseModel):
    username:str=Field(min_length=3,max_length=60)
    password:str=Field(min_length=3,max_length=200)
class Registration(Credentials):
    full_name:str=Field(min_length=1,max_length=100)

class ProfileUpdate(BaseModel):
    model_config=ConfigDict(extra="forbid")
    full_name:str=Field(min_length=1,max_length=100)

    @field_validator("full_name",mode="before")
    @classmethod
    def trim_full_name(cls,value):
        return value.strip() if isinstance(value,str) else value

class PasswordUpdate(BaseModel):
    model_config=ConfigDict(extra="forbid")
    current_password:str=Field(min_length=3,max_length=200)
    new_password:str=Field(min_length=3,max_length=200)

def public_user(account):
    return {key:account[key] for key in ("user_id","username","full_name","role")}

def current_account(connection,request,lock=False):
    identity=user(request).get("user_id")
    if not isinstance(identity,str):raise HTTPException(401,"Invalid or expired token")
    if lock:
        # A write locks the account on both SQLite and PostgreSQL, preventing a
        # profile edit and password change from overwriting each other's data.
        connection.execute(text("UPDATE records SET data=data WHERE id=:id"),{"id":identity})
    account=read(connection,identity)
    if not account:raise HTTPException(401,"Invalid or expired token")
    return account

def matches_password(password,stored_hash):
    return secrets.compare_digest(stored_hash,password_hash(password,stored_hash.split(":")[0]))
@app.post("/api/v1/auth/register",status_code=201)
def register(body:Registration):
    account={"user_id":body.username,"username":body.username,"password_hash":password_hash(body.password),"role":"CUSTOMER","full_name":body.full_name}
    with db.begin() as c:
        claim=c.execute(text("INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO NOTHING"),{"id":body.username,"data":json.dumps(account)})
        if not claim.rowcount: raise HTTPException(409,"Username already exists")
        write(c,body.username,account)
    return {"username":body.username,"role":"CUSTOMER"}
@app.post("/api/v1/auth/login")
def login(body:Credentials):
    with db.connect() as c: u=read(c,body.username)
    if not u or not matches_password(body.password,u["password_hash"]): raise HTTPException(401,"Invalid credentials")
    payload={"user_id":u["user_id"],"role":u["role"],"exp":datetime.now(timezone.utc)+timedelta(hours=8)}
    return {"access_token":jwt.encode(payload,SECRET,algorithm="HS256"),"token_type":"bearer","role":u["role"],"username":u["username"],"full_name":u["full_name"],"user":public_user(u)}

@app.get("/api/v1/auth/me")
def me(request:Request):
    with db.connect() as connection:
        return public_user(current_account(connection,request))

@app.patch("/api/v1/auth/me")
def update_profile(body:ProfileUpdate,request:Request):
    with db.begin() as connection:
        account=current_account(connection,request,lock=True)
        account["full_name"]=body.full_name
        write(connection,account["user_id"],account)
        return public_user(account)

@app.post("/api/v1/auth/password")
def change_password(body:PasswordUpdate,request:Request):
    with db.begin() as connection:
        account=current_account(connection,request,lock=True)
        if not matches_password(body.current_password,account["password_hash"]):
            raise HTTPException(400,"Current password is incorrect")
        if body.current_password==body.new_password:
            raise HTTPException(400,"New password must differ from current password")
        account["password_hash"]=password_hash(body.new_password)
        write(connection,account["user_id"],account)
    # Existing JWTs retain their normal expiry; services verify them independently.
    return {"status":"UPDATED"}

@app.get("/api/v1/auth/verify")
def verify(request:Request): return user(request)

from services.common.contracts import install_contract
install_contract(app,"auth")
