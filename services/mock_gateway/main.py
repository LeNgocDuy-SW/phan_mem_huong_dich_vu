import asyncio,time
from fastapi import Request,HTTPException
from pydantic import BaseModel,Field
from services.common.runtime import app,database,read,write,internal
app=app("Mock External Gateway");db=database("gateway")
class Charge(BaseModel):
    tx_id:str
    amount:int=Field(gt=0)
@app.post("/charge")
async def charge(body:Charge,request:Request):
    internal(request)
    mode=request.headers.get("X-Mock-Mode","NORMAL")
    with db.begin() as c:
        existing=read(c,body.tx_id)
        if not existing:
            existing={"status":"FAILED" if mode=="FAIL" else "SUCCESS","ready_at":time.time()+(4 if mode=="TIMEOUT" else .2),"gateway_ref_id":body.tx_id,"amount":body.amount}
            write(c,body.tx_id,existing)
    await asyncio.sleep(6 if mode=="TIMEOUT" else .2)
    if existing["status"]=="FAILED":raise HTTPException(402,"Payment declined")
    return existing
@app.get("/transactions/{tx_id}")
def verify(tx_id:str,request:Request):
    internal(request)
    with db.connect() as c:r=read(c,tx_id)
    if not r or r["ready_at"]>time.time():return {"status":"PENDING"}
    return r
@app.post("/notifications")
def notify(body:dict,request:Request):
    internal(request)
    return {"status":"DELIVERED","order_id":body.get("order_id")}

from services.common.contracts import install_contract
install_contract(app,"gateway")
