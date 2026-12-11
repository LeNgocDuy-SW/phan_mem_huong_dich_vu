"""Start/stop the local demo without touching an unrelated process or database."""

import importlib.util
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import time
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
RUNTIME = ROOT / ".runtime"
PID_FILE = RUNTIME / "local-pids.json"
MODULES = (
    "services.auth_service.app.main:app",
    "services.inventory_service.app.main:app",
    "services.order_service.app.main:app",
    "services.payment_service.app.main:app",
    "services.mock_gateway.main:app",
)


def process_identity(pid):
    """Return the process birth time, so a recycled PID is never trusted."""
    try:
        if os.name == "nt":
            import ctypes
            from ctypes import wintypes

            kernel = ctypes.WinDLL("kernel32", use_last_error=True)
            kernel.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
            kernel.OpenProcess.restype = wintypes.HANDLE
            kernel.GetProcessTimes.argtypes = (wintypes.HANDLE,) + (ctypes.POINTER(wintypes.FILETIME),) * 4
            kernel.CloseHandle.argtypes = (wintypes.HANDLE,)
            handle = kernel.OpenProcess(0x1000, False, pid)
            if not handle:
                return None
            try:
                created, exited, kernel_time, user_time = (wintypes.FILETIME() for _ in range(4))
                if not kernel.GetProcessTimes(handle, ctypes.byref(created), ctypes.byref(exited), ctypes.byref(kernel_time), ctypes.byref(user_time)):
                    return None
                if exited.dwLowDateTime or exited.dwHighDateTime:
                    return None
                return str((created.dwHighDateTime << 32) | created.dwLowDateTime)
            finally:
                kernel.CloseHandle(handle)
        stat_file = Path(f"/proc/{pid}/stat")
        if stat_file.exists():
            fields = stat_file.read_text().rsplit(")", 1)[1].split()
            boot_id = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
            return None if fields[0] == "Z" else f"{boot_id}:{fields[19]}"
        result = subprocess.run(["ps", "-p", str(pid), "-o", "lstart="], capture_output=True, text=True, check=False)
        return result.stdout.strip() or None
    except (OSError, ValueError, IndexError):
        return None


def load_records():
    if not PID_FILE.exists():
        return []
    try:
        data = json.loads(PID_FILE.read_text(encoding="utf-8"))
        # Older versions saved only PID numbers. Their owners cannot be verified.
        if isinstance(data, list) and all(type(pid) is int for pid in data):
            return []
        records = data["processes"]
        if not isinstance(records, list) or not all(
            isinstance(record, dict)
            and type(record.get("pid")) is int
            and record["pid"] > 0
            and isinstance(record.get("identity"), str)
            and bool(record["identity"])
            for record in records
        ):
            raise ValueError("Invalid process records")
        return records
    except (OSError, ValueError, TypeError, KeyError) as error:
        raise SystemExit(f"Cannot read {PID_FILE}: {error}. Inspect the file before removing it.") from error


def owns_process(record):
    return process_identity(record["pid"]) == record["identity"]


def save_records(records):
    temporary = PID_FILE.with_suffix(".tmp")
    temporary.write_text(json.dumps({"version": 1, "processes": records}), encoding="utf-8")
    temporary.replace(PID_FILE)


def stop():
    records = load_records()
    remaining = []
    for record in records:
        if not owns_process(record):
            continue
        try:
            os.kill(record["pid"], signal.SIGTERM)
            remaining.append(record)
        except ProcessLookupError:
            pass
        except OSError as error:
            print(f"Cannot stop PID {record['pid']}: {error}", file=sys.stderr)
            remaining.append(record)
    deadline = time.monotonic() + 10
    while remaining and time.monotonic() < deadline:
        remaining = [record for record in remaining if owns_process(record)]
        if remaining:
            time.sleep(0.1)
    if remaining:
        save_records(remaining)
        raise SystemExit("Some demo processes are still running. Retry --stop; PID records were retained.")
    if PID_FILE.exists():
        PID_FILE.unlink()
    print("Stopped verified demo processes. Stale/unverified PID numbers were ignored.")


def port_available(port):
    with socket.socket() as connection:
        connection.settimeout(0.3)
        return connection.connect_ex(("127.0.0.1", port)) != 0


def healthy(port):
    try:
        with urlopen(f"http://127.0.0.1:{port}/health", timeout=0.5) as response:
            return response.status == 200 and json.load(response).get("status") == "ok"
    except (OSError, ValueError, AttributeError):
        return False


def wait_for_services(processes, timeout=30):
    deadline = time.monotonic() + timeout
    pending = set(range(len(processes)))
    while time.monotonic() < deadline:
        for index, process in enumerate(processes):
            if process.poll() is not None:
                raise RuntimeError(f"Service on port {8000 + index} exited. See .runtime/local-{8000 + index}.log")
        pending = {index for index in pending if not healthy(8000 + index)}
        if not pending:
            return
        time.sleep(0.1)
    ports = ", ".join(str(8000 + index) for index in sorted(pending))
    raise RuntimeError(f"Services did not become healthy on ports {ports}. See .runtime/local-*.log")


def start():
    if any(owns_process(record) for record in load_records()):
        raise SystemExit("Demo processes are already running. Use --stop first.")
    missing = [name for name in ("uvicorn", "fastapi", "sqlalchemy", "httpx", "jwt") if importlib.util.find_spec(name) is None]
    if missing:
        raise SystemExit(f"Missing dependencies for {sys.executable}: {', '.join(missing)}. Install with this interpreter: -m pip install -r requirements.txt")
    occupied = [str(port) for port in range(8000, 8005) if not port_available(port)]
    if occupied:
        raise SystemExit(f"Ports already in use: {', '.join(occupied)}. No services were started.")
    RUNTIME.mkdir(exist_ok=True)
    processes, records = [], []
    save_records(records)
    try:
        for index, module in enumerate(MODULES):
            port = 8000 + index
            with (RUNTIME / f"local-{port}.log").open("ab") as log:
                process = subprocess.Popen(
                    [sys.executable, "-m", "uvicorn", module, "--host", "127.0.0.1", "--port", str(port)],
                    cwd=ROOT,
                    stdout=log,
                    stderr=log,
                    creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
                )
            processes.append(process)
            identity = process_identity(process.pid)
            if identity is None:
                raise RuntimeError(f"Cannot track service on port {port}. See .runtime/local-{port}.log")
            records.append({"pid": process.pid, "identity": identity, "port": port})
            save_records(records)
        wait_for_services(processes)
    except BaseException:
        for process in processes:
            if process.poll() is None:
                process.terminate()
        for process in processes:
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
        PID_FILE.unlink(missing_ok=True)
        raise
    print("Started ports 8000..8004; all services are healthy. Logs in .runtime")


def main():
    try:
        if "--stop" in sys.argv[1:]:
            stop()
        else:
            start()
    except RuntimeError as error:
        raise SystemExit(str(error)) from error


if __name__ == "__main__":
    main()
