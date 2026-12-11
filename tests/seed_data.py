"""Idempotent seeds are loaded by each service at database initialization.
Run service startup to create demo users and menu; existing data is retained.
"""
if __name__=="__main__":
    import httpx
    r=httpx.get("http://localhost:8001/api/v1/menu");r.raise_for_status();print(r.json())
