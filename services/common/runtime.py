import os, json, uuid, logging, hashlib, secrets
from datetime import datetime, timedelta, timezone
import jwt
from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import create_engine, text
from sqlalchemy.pool import NullPool

SECRET=os.getenv("JWT_SECRET", "local-demo-secret-change-before-deployment-2026")
INTERNAL=os.getenv("INTERNAL_TOKEN", "local-internal-token")
from services.common.models import metadata,SERVICE_TABLES,project
ENGINE_NAMES={}
log=logging.getLogger("soa")
logging.basicConfig(level=logging.INFO)
def database(name):
    url=os.getenv("DATABASE_URL", f"sqlite:///.runtime/{name}.db")
    os.makedirs(".runtime",exist_ok=True)
    engine=create_engine(url, poolclass=NullPool, connect_args={"timeout":30} if url.startswith("sqlite") else {})
    with engine.begin() as c:
        c.execute(text("CREATE TABLE IF NOT EXISTS records (id VARCHAR(200) PRIMARY KEY, data TEXT NOT NULL)"))
    metadata.create_all(engine,tables=SERVICE_TABLES[name])
    ENGINE_NAMES[engine]=name
    with engine.begin() as c:
        for row in c.execute(text("SELECT id,data FROM records")).fetchall():project(c,name,row[0],json.loads(row[1]))
    return engine
def read(c,key):
    row=c.execute(text("SELECT data FROM records WHERE id=:id"),{"id":key}).first()
    return json.loads(row[0]) if row else None
def write(c,key,value):
    project(c,ENGINE_NAMES[c.engine],key,value)
    c.execute(text("INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO UPDATE SET data=excluded.data"),{"id":key,"data":json.dumps(value)})
def all_records(c,prefix):
    return [json.loads(r[0]) for r in c.execute(text("SELECT data FROM records WHERE id LIKE :p ORDER BY id"),{"p":prefix+"%"})]
def app(title):
    a=FastAPI(title=title,openapi_version="3.0.3")
    a.add_middleware(
        CORSMiddleware,
        allow_origins=["http://localhost:8080"],
        allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
        allow_methods=["*"],
        allow_headers=["*"],
        expose_headers=["X-Correlation-ID"],
    )
    @a.middleware("http")
    async def trace(request,call_next):
        cid=request.headers.get("X-Correlation-ID",str(uuid.uuid4()))
        request.state.cid=cid
        response=await call_next(request)
        response.headers["X-Correlation-ID"]=cid
        log.info("service=%s correlation=%s method=%s path=%s status=%s",title,cid,request.method,request.url.path,response.status_code)
        return response
    @a.get("/health")
    def health(): return {"status":"ok"}
    return a
def user(request:Request,role=None):
    try:
        token=request.headers.get("Authorization","").removeprefix("Bearer ")
        u=jwt.decode(token,SECRET,algorithms=["HS256"])
    except jwt.InvalidTokenError: raise HTTPException(401,"Invalid or expired token")
    if role and u["role"]!=role: raise HTTPException(403,"Insufficient permissions")
    return u
def internal(request):
    if not secrets.compare_digest(request.headers.get("X-Internal-Token",""),INTERNAL): raise HTTPException(403,"Internal access only")
def headers(request): return {"X-Internal-Token":INTERNAL,"X-Correlation-ID":request.state.cid,"X-Mock-Mode":request.headers.get("X-Mock-Mode","NORMAL")}
def password_hash(password,salt=None):
    salt=salt or secrets.token_hex(16)
    return salt+":"+hashlib.pbkdf2_hmac("sha256",password.encode(),salt.encode(),200000).hex()
