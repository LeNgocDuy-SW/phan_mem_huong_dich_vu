from fastapi import Request,HTTPException
from pydantic import BaseModel,Field
from sqlalchemy import text
from services.common.runtime import app,database,read,write,internal,user
app=app("Menu & Inventory")
db=database("inventory")
with db.begin() as c:
    c.execute(text("CREATE TABLE IF NOT EXISTS menu_items (id INTEGER PRIMARY KEY,name VARCHAR(100) NOT NULL,price INTEGER NOT NULL,available_quantity INTEGER NOT NULL CHECK(available_quantity>=0),version INTEGER NOT NULL)"))
    for i,name,price in [(1,"Phở bò",75000),(2,"Cơm tấm",60000),(3,"Burger bò",69000),(4,"Khoai tây chiên",29000),(5,"Trà đào",35000),(6,"Kem vani",25000)]:
        c.execute(text("INSERT INTO menu_items VALUES (:id,:name,:price,30,1) ON CONFLICT(id) DO NOTHING"),{"id":i,"name":name,"price":price})
    # Repair only the known damaged demo names; preserve quantities and custom names.
    for item_id,old_name,name in [(1,"Ph? b?","Phở bò"),(2,"C?m t?m","Cơm tấm"),(3,"Burger b?","Burger bò"),(4,"Khoai t?y chi?n","Khoai tây chiên"),(5,"Tr? ??o","Trà đào")]:
        c.execute(text("UPDATE menu_items SET name=:name WHERE id=:id AND name=:old_name"),{"id":item_id,"name":name,"old_name":old_name})
class Line(BaseModel):
    item_id:int=Field(gt=0)
    quantity:int=Field(gt=0,le=100)
class Reservation(BaseModel):
    order_id:str=Field(min_length=1,max_length=100)
    items:list[Line]=Field(min_length=1,max_length=50)
class OrderRef(BaseModel):
    order_id:str
    reason:str=""
class Stock(BaseModel):
    available_quantity:int=Field(ge=0,le=100000)
@app.get("/api/v1/menu")
def menu():
    with db.connect() as c: return [dict(r) for r in c.execute(text("SELECT * FROM menu_items ORDER BY id")).mappings()]
@app.patch("/api/v1/menu/{item_id}/stock")
def stock(item_id:int,body:Stock,request:Request):
    user(request,"KITCHEN")
    with db.begin() as c:
        r=c.execute(text("UPDATE menu_items SET available_quantity=:qty,version=version+1 WHERE id=:id"),{"qty":body.available_quantity,"id":item_id})
        if not r.rowcount: raise HTTPException(404,"Item not found")
    return {"status":"UPDATED"}
@app.post("/api/v1/inventory/reserve")
def reserve(body:Reservation,request:Request):
    internal(request)
    quantities={}
    for line in body.items: quantities[line.item_id]=quantities.get(line.item_id,0)+line.quantity
    with db.begin() as c:
        claim=c.execute(text("INSERT INTO records(id,data) VALUES (:id,:data) ON CONFLICT(id) DO NOTHING"),{"id":body.order_id,"data":'{"status":"PROCESSING"}'})
        previous=read(c,body.order_id)
        if not claim.rowcount:
            if previous["quantities"]!={str(k):v for k,v in quantities.items()}: raise HTTPException(409,"Reservation payload conflict")
            return previous
        total=0; details=[]
        for item_id,quantity in sorted(quantities.items()):
            row=c.execute(text("SELECT * FROM menu_items WHERE id=:id"),{"id":item_id}).mappings().first()
            if not row: raise HTTPException(409,"Item unavailable")
            changed=c.execute(text("UPDATE menu_items SET available_quantity=available_quantity-:qty,version=version+1 WHERE id=:id AND version=:v AND available_quantity>=:qty"),{"qty":quantity,"id":item_id,"v":row["version"]})
            if not changed.rowcount: raise HTTPException(409,"Stock conflict or sold out")
            total+=row["price"]*quantity
            details.append({"item_id":item_id,"item_name":row["name"],"quantity":quantity,"unit_price":row["price"]})
        result={"status":"RESERVED","total_amount":total,"quantities":{str(k):v for k,v in quantities.items()},"items":details}
        write(c,body.order_id,result)
        return result

def transition(body,request,target):
    internal(request)
    with db.begin() as c:
        # Serialize reservation transition across independent requests/processes.
        c.execute(text("UPDATE records SET data=data WHERE id=:id"),{"id":body.order_id})
        r=read(c,body.order_id)
        if not r: raise HTTPException(404,"Reservation not found")
        if r["status"]==target:return r
        if r["status"]=="RELEASED":raise HTTPException(409,"Already released")
        if target=="RELEASED":
            for item_id,quantity in r["quantities"].items(): c.execute(text("UPDATE menu_items SET available_quantity=available_quantity+:qty,version=version+1 WHERE id=:id"),{"qty":quantity,"id":int(item_id)})
        r["status"]=target;write(c,body.order_id,r);return r
@app.post("/api/v1/inventory/release")
def release(body:OrderRef,request:Request):return transition(body,request,"RELEASED")
@app.post("/api/v1/inventory/confirm")
def confirm(body:OrderRef,request:Request):return transition(body,request,"CONFIRMED")

@app.get("/api/v1/inventory/reservations/{order_id}")
def reservation(order_id:str,request:Request):
    """Read the existing reservation after a lost response, without reserving again."""
    internal(request)
    with db.connect() as c:result=read(c,order_id)
    if not result:raise HTTPException(404,"Reservation not found")
    return result

from services.common.contracts import install_contract
install_contract(app,"inventory")

