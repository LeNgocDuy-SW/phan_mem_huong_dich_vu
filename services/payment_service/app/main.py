import os,uuid
import httpx
from fastapi import Request,HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel,Field
from sqlalchemy import text
import json
from services.common.runtime import app,database,read,write,internal,headers,all_records
app=app("Payment & Billing");db=database("payment")
GATEWAY=os.getenv("GATEWAY_URL","http://localhost:8004")
class Charge(BaseModel):
    order_id:str
    amount:int=Field(gt=0)
@app.post("/api/v1/payments/charge")
async def charge(body:Charge,request:Request):
    internal(request)
    with db.begin() as c:
        proposed={"tx_id":str(uuid.uuid4()),"order_id":body.order_id,"amount":body.amount,"status":"PENDING"}
        claim=c.execute(text("INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO NOTHING"),{"id":body.order_id,"data":json.dumps(proposed)})
        old=read(c,body.order_id)
        if not claim.rowcount:
            if old["amount"]!=body.amount:raise HTTPException(409,"Payment amount conflict")
            return JSONResponse(old,status_code={"FAILED":402,"UNKNOWN_TIMEOUT":504,"PENDING":504}.get(old["status"],200))
        tx=proposed;write(c,body.order_id,tx)
    try:
        async with httpx.AsyncClient(timeout=3) as client:
            r=await client.post(GATEWAY+"/charge",json={"tx_id":tx["tx_id"],"amount":body.amount},headers=headers(request))
        if r.status_code==402:tx["status"]="FAILED"
        elif r.is_success:tx.update(status="SUCCESS",gateway_ref_id=r.json()["gateway_ref_id"])
        else:tx["status"]="UNKNOWN_TIMEOUT"
    except (httpx.RequestError,ValueError,KeyError,TypeError):tx["status"]="UNKNOWN_TIMEOUT"
    with db.begin() as c:
        c.execute(text("UPDATE records SET data=data WHERE id=:id"),{"id":body.order_id})
        current=read(c,body.order_id)
        # A late request must not overwrite a definitive reconciliation result.
        if current["status"] not in ("SUCCESS","FAILED"):
            write(c,body.order_id,tx)
        else:tx=current
    return JSONResponse(tx,status_code={"FAILED":402,"UNKNOWN_TIMEOUT":504}.get(tx["status"],200))

async def verify_existing(tx,request):
    if tx["status"] in ("PENDING","UNKNOWN_TIMEOUT"):
        try:
            async with httpx.AsyncClient(timeout=3) as client:r=await client.get(GATEWAY+"/transactions/"+tx["tx_id"],headers=headers(request))
            if r.is_success and r.json()["status"] in ("SUCCESS","FAILED"):
                with db.begin() as c:
                    c.execute(text("UPDATE records SET data=data WHERE id=:id"),{"id":tx["order_id"]})
                    current=read(c,tx["order_id"])
                    if current["status"] not in ("SUCCESS","FAILED"):
                        current["status"]=r.json()["status"]
                        if r.json().get("gateway_ref_id"):current["gateway_ref_id"]=r.json()["gateway_ref_id"]
                        write(c,current["order_id"],current)
                    tx=current
        except (httpx.RequestError,ValueError,KeyError,TypeError):pass
    return tx

@app.get("/api/v1/payments/transactions/{tx_id}/verify")
async def verify(tx_id:str,request:Request):
    internal(request)
    with db.connect() as c:tx=next((r for r in all_records(c,"") if r["tx_id"]==tx_id),None)
    if not tx:raise HTTPException(404,"Transaction not found")
    return await verify_existing(tx,request)

@app.get("/api/v1/payments/orders/{order_id}/verify")
async def verify_order(order_id:str,request:Request):
    """Lookup only: never create/charge a transaction when the Order reply was lost."""
    internal(request)
    with db.connect() as c:tx=read(c,order_id)
    if not tx:raise HTTPException(404,"Transaction not found")
    return await verify_existing(tx,request)

from services.common.contracts import install_contract
install_contract(app,"payment")
