"""Run existing HTTP scenarios on private processes, ports and SQLite databases."""
from pathlib import Path
import json
import os
import socket
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

import httpx
import pytest

ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent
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
        summary["final_menu"] = client.get(f"http://127.0.0.1:{ports['inventory']}/api/v1/menu").json()
        response = client.post(f"http://127.0.0.1:{ports['auth']}/api/v1/auth/login",
                               json={"username": "customer1", "password": "123"})
        authorization = {"Authorization": "Bearer " + response.json()["access_token"]}
        summary["orders"] = client.get(f"http://127.0.0.1:{ports['order']}/api/v1/orders", headers=authorization).json()
    finally:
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
    print(json.dumps({k: v for k, v in summary.items() if k not in {"initial_menu", "final_menu", "orders", "tests"}}, indent=2))
    return summary["pytest_exit_code"]


if __name__ == "__main__":
    raise SystemExit(main())
