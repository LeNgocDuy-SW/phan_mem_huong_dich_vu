from sqlalchemy import MetaData,Table,Column,String,Integer,Text
metadata=MetaData()
def table(name,*cols):return Table(name,metadata,Column("id",String(200),primary_key=True),*cols)
users=table("users",Column("username",String(60),unique=True),Column("password_hash",Text),Column("role",String(20)),Column("full_name",String(100)))
orders=table("orders",Column("user_id",String(60)),Column("table_number",Integer),Column("total_amount",Integer),Column("status",String(40)),Column("payment_tx_id",String(100)),Column("correlation_id",String(100)),Column("created_at",String(40)))
order_items=table("order_items",Column("order_id",String(100)),Column("item_id",Integer),Column("item_name",String(100)),Column("quantity",Integer),Column("unit_price",Integer))
idempotency_keys=table("idempotency_keys",Column("key",String(200),unique=True),Column("request_hash",String(64)),Column("response_status",Integer),Column("response_body",Text),Column("created_at",String(40)))
transactions=table("transactions",Column("order_id",String(100),unique=True),Column("amount",Integer),Column("status",String(40)),Column("gateway_ref_id",String(100)),Column("created_at",String(40)))
inventory_reservations=table("inventory_reservations",Column("order_id",String(100)),Column("item_id",Integer),Column("quantity",Integer),Column("status",String(40)),Column("created_at",String(40)))
SERVICE_TABLES={"auth":[users],"order":[orders,order_items,idempotency_keys],"payment":[transactions],"inventory":[inventory_reservations],"gateway":[]}
def project(connection,service,key,value):
    import json
    from datetime import datetime,timezone
    now=datetime.now(timezone.utc).isoformat()
    def upsert(t,identity,data):
        row={"id":identity,**data}
        existing=connection.execute(t.select().where(t.c.id==identity)).first()
        if existing:connection.execute(t.update().where(t.c.id==identity).values(**data))
        else:connection.execute(t.insert().values(**row))
    if service=="auth":upsert(users,key,{k:value.get(k) for k in ["username","password_hash","role","full_name"]})
    elif service=="payment":upsert(transactions,value["tx_id"],{**{k:value.get(k) for k in ["order_id","amount","status","gateway_ref_id"]},"created_at":value.setdefault("created_at",now)})
    elif service=="inventory":
        for item_id,qty in value["quantities"].items():upsert(inventory_reservations,key+":"+item_id,{"order_id":key,"item_id":int(item_id),"quantity":qty,"status":value["status"],"created_at":value.setdefault("created_at",now)})
    elif service=="order" and key.startswith("order:"):
        upsert(orders,value["id"],{**{k:value.get(k) for k in ["user_id","table_number","total_amount","status","payment_tx_id","correlation_id"]},"created_at":value.setdefault("created_at",now)})
        for i,item in enumerate(value["items"]):upsert(order_items,value["id"]+":"+str(i),{"order_id":value["id"],**item})
    elif service=="order" and key.startswith("idem:"):
        upsert(idempotency_keys,key,{"key":key,"request_hash":value["hash"],"response_status":value.get("response_status",201 if value["response"] else None),"response_body":json.dumps(value["response"]),"created_at":value.setdefault("created_at",now)})
