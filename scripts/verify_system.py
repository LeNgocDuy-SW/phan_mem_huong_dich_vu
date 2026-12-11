"""Run existing HTTP scenarios on private processes, ports and SQLite databases."""
from pathlib import Path
import json
import os
import socket
import subprocess
import sys
import time
import threading
import sqlite3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import xml.etree.ElementTree as ET

import httpx
import pytest

ROOT = Path(__file__).resolve().parents[1]
import argparse
parser = argparse.ArgumentParser()
parser.add_argument("--output", default=".runtime/completion-verification-20261126")
args = parser.parse_args()
OUT = (ROOT / args.output).resolve()
if not OUT.is_relative_to(ROOT.resolve()):
    raise SystemExit("Output must stay inside the project")
OUT.mkdir(parents=True, exist_ok=False)
MODULES = {
    "auth": "services.auth_service.app.main:app",
    "inventory": "services.inventory_service.app.main:app",
    "order": "services.order_service.app.main:app",
    "payment": "services.payment_service.app.main:app",
    "gateway": "services.mock_gateway.main:app",
}


def free_port():
    with socket.socket() as connection:
        connection.bind(("127.0.0.1", 0))
        return connection.getsockname()[1]


def main():
    ports = {}
    for name in MODULES:
        candidate = free_port()
        while candidate in ports.values():
            candidate = free_port()
        ports[name] = candidate
    port_map = dict(zip(range(8000, 8005), ports.values()))
    env = os.environ.copy()
    env.update({"JWT_SECRET": "audit-only-secret-20261126-private-databases",
                "INTERNAL_TOKEN": "audit-only-internal-20261126",
                "PYTHONIOENCODING": "utf-8",
                "NO_PROXY": "127.0.0.1,localhost"})
    for name in ("inventory", "payment", "gateway"):
        env[name.upper() + "_URL"] = f"http://127.0.0.1:{ports[name]}"
    fault = {"path": None, "mode": None, "triggered": 0}
    fault_lock = threading.Lock()

    class Proxy(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            self.forward()

        def do_POST(self):
            self.forward()

        def forward(self):
            data = self.rfile.read(int(self.headers.get("Content-Length", "0")))
            service = "inventory" if "/inventory/" in self.path else "payment"
            with fault_lock:
                fail = fault["path"] == self.path
                mode = fault["mode"] if fail else None
                if fail:
                    fault["path"] = None
                    fault["triggered"] += 1
            if mode == "http503":
                self.send_response(503)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b'{"detail":"Simulated infrastructure outage"}')
                return
            with httpx.Client(timeout=20, trust_env=False) as upstream:
                response = upstream.request(self.command, f"http://127.0.0.1:{ports[service]}{self.path}",
                                            content=data, headers={key:value for key,value in self.headers.items()
                                                                   if key.lower() not in {"host", "content-length", "connection"}})
            if mode == "lost_reply":
                # The real service committed and returned; drop the downstream reply.
                self.connection.shutdown(socket.SHUT_RDWR)
                self.connection.close()
                self.close_connection = True
                return
            self.send_response(response.status_code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(response.content)))
            self.end_headers()
            self.wfile.write(response.content)

    proxy = ThreadingHTTPServer(("127.0.0.1", 0), Proxy)
    proxy_thread = threading.Thread(target=proxy.serve_forever, daemon=True)
    proxy_thread.start()
    env["INVENTORY_URL"] = env["PAYMENT_URL"] = f"http://127.0.0.1:{proxy.server_port}"
    os.environ["INTERNAL_TOKEN"] = env["INTERNAL_TOKEN"]
    summary = {"date": "2026-11-26", "database": "isolated SQLite",
               "ports": ports, "command": "existing tests/test_soa_scenarios.py; runtime URL remap only"}
    processes, logs = [], []
    client = httpx.Client(timeout=3, trust_env=False)
    try:
        for name, module in MODULES.items():
            service_env = dict(env, DATABASE_URL="sqlite:///" + (OUT / (name + ".db")).as_posix())
            logfile = (OUT / (name + ".log")).open("w", encoding="utf-8")
            logs.append(logfile)
            process = subprocess.Popen(
                [sys.executable, "-m", "uvicorn", module, "--host", "127.0.0.1", "--port", str(ports[name])],
                cwd=ROOT, env=service_env, stdout=logfile, stderr=subprocess.STDOUT,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            processes.append(process)
        deadline = time.monotonic() + 40
        pending = set(MODULES)
        while pending and time.monotonic() < deadline:
            for name in list(pending):
                try:
                    response = client.get(f"http://127.0.0.1:{ports[name]}/health")
                    if response.status_code == 200:
                        pending.remove(name)
                except httpx.RequestError:
                    pass
            if pending:
                time.sleep(0.2)
        if pending:
            raise RuntimeError("Services failed health check: " + ", ".join(pending))
        summary["health"] = "5/5 HTTP 200"
        for name in MODULES:
            response = client.get(f"http://127.0.0.1:{ports[name]}/openapi.json")
            response.raise_for_status()
            (OUT / (name + "-openapi.json")).write_text(
                json.dumps(response.json(), ensure_ascii=False, indent=2), encoding="utf-8")
        summary["initial_menu"] = client.get(f"http://127.0.0.1:{ports['inventory']}/api/v1/menu").json()

        class PrivatePorts:
            def pytest_collection_modifyitems(self, items):
                for item in items:
                    if item.module.__name__.endswith("test_soa_scenarios"):
                        item.module.url = lambda port, path: f"http://127.0.0.1:{port_map[port]}/api/v1{path}"

        start = time.monotonic()
        summary["pytest_exit_code"] = int(pytest.main(
            [str(ROOT / "tests/test_soa_scenarios.py"), "-q", "-p", "no:cacheprovider",
             "--junitxml=" + str(OUT / "integration-results.xml")], plugins=[PrivatePorts()]))
        summary["elapsed_seconds"] = round(time.monotonic() - start, 2)
        tree = ET.parse(OUT / "integration-results.xml")
        summary["tests"] = [{"name": c.attrib["name"], "seconds": c.attrib.get("time"),
                            "result": "failed" if c.find("failure") is not None or c.find("error") is not None else "passed"}
                           for c in tree.findall(".//testcase")]
        response = client.post(f"http://127.0.0.1:{ports['auth']}/api/v1/auth/login",
                               json={"username": "customer1", "password": "123"})
        authorization = {"Authorization": "Bearer " + response.json()["access_token"]}
        summary["transport_recovery"] = []
        for name, path, mode, expected in [
            ("reserve_reply_lost_after_commit", "/api/v1/inventory/reserve", "lost_reply", "INVENTORY_UNKNOWN"),
            ("payment_reply_lost_after_charge", "/api/v1/payments/charge", "lost_reply", "PAYMENT_UNKNOWN"),
            ("inventory_http503", "/api/v1/inventory/reserve", "http503", "INVENTORY_UNKNOWN"),
        ]:
            before = client.get(f"http://127.0.0.1:{ports['inventory']}/api/v1/menu").json()[0]["available_quantity"]
            with fault_lock:
                fault.update(path=path, mode=mode)
            request_headers = {**authorization, "X-Idempotency-Key":name, "X-Correlation-ID":name}
            payload = {"table_number":1,"items":[{"item_id":1,"quantity":1}]}
            response = client.post(f"http://127.0.0.1:{ports['order']}/api/v1/orders", headers=request_headers, json=payload, timeout=25)
            initial = response.json()
            assert response.status_code == 201 and initial["status"] == expected, initial
            assert initial.get("reason") != "OUT_OF_STOCK", initial
            result = client.post(f"http://127.0.0.1:{ports['order']}/api/v1/orders/{initial['id']}/reconcile", headers=request_headers, timeout=25)
            assert result.status_code == 200 and result.json()["status"] == "CONFIRMED", result.text
            replay = client.post(f"http://127.0.0.1:{ports['order']}/api/v1/orders", headers=request_headers, json=payload, timeout=25)
            assert replay.json()["id"] == initial["id"] and replay.json()["status"] == "CONFIRMED"
            after = client.get(f"http://127.0.0.1:{ports['inventory']}/api/v1/menu").json()[0]["available_quantity"]
            assert after == before - 1
            with sqlite3.connect(OUT / "payment.db") as connection:
                count = connection.execute("SELECT COUNT(*) FROM transactions WHERE order_id=?", (initial["id"],)).fetchone()[0]
            with sqlite3.connect(OUT / "gateway.db") as connection:
                charge_count = connection.execute("SELECT COUNT(*) FROM records WHERE id=?", (result.json()["payment_tx_id"],)).fetchone()[0]
            assert count == charge_count == 1
            summary["transport_recovery"].append({"scenario":name, "result":"passed", "first":initial,
                                                  "recovered":result.json(), "stock_before":before,"stock_after":after,
                                                  "payment_transactions":count,"gateway_transactions":charge_count})
        assert fault["triggered"] == 3
        summary["final_menu"] = client.get(f"http://127.0.0.1:{ports['inventory']}/api/v1/menu").json()
        summary["orders"] = client.get(f"http://127.0.0.1:{ports['order']}/api/v1/orders", headers=authorization).json()
    finally:
        proxy.shutdown()
        proxy.server_close()
        proxy_thread.join(timeout=5)
        client.close()
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
        for logfile in logs:
            logfile.close()
        summary["owned_processes_stopped"] = all(p.poll() is not None for p in processes)
        (OUT / "integration-summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    compact = {k: v for k, v in summary.items() if k not in {"initial_menu", "final_menu", "orders", "tests", "transport_recovery"}}
    compact["transport_recovery"] = [{"scenario":case["scenario"],"result":case["result"]} for case in summary.get("transport_recovery", [])]
    print(json.dumps(compact, indent=2))
    return summary["pytest_exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
