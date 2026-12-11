"""Prepare a fresh, isolated SQLite demo session without erasing existing data.

The command deliberately never resets an existing directory. To replay from a
known state, prepare another named session under .runtime/demo-sessions/ and
start its services with --serve in five terminals.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
SESSIONS = ROOT / ".runtime" / "demo-sessions"
SERVICES = {
    "auth": "services.auth_service.app.main",
    "inventory": "services.inventory_service.app.main",
    "order": "services.order_service.app.main",
    "payment": "services.payment_service.app.main",
    "gateway": "services.mock_gateway.main",
}
MANIFEST = "demo-session.json"


def checked_target(value):
    """Resolve before using a path; only a named session directory is allowed."""
    path = Path(value)
    if not path.is_absolute():
        path = ROOT / path
    resolved = path.resolve()
    allowed = SESSIONS.resolve()
    # Reject .runtime, source directories and traversal outside the workspace.
    if allowed == resolved or not resolved.is_relative_to(allowed):
        raise ValueError("Target must be a named directory under .runtime/demo-sessions/.")
    # Path.resolve follows Windows junctions/symlinks. The resolved path must
    # still be inside the real workspace, not merely under a linked parent.
    if not resolved.is_relative_to(ROOT.resolve()):
        raise ValueError("Target resolves outside the project workspace.")
    return resolved


def environment(directory, name, base_port):
    env = os.environ.copy()
    env["DATABASE_URL"] = "sqlite:///" + (directory / (name + ".db")).as_posix()
    env["INVENTORY_URL"] = f"http://127.0.0.1:{base_port + 1}"
    env["PAYMENT_URL"] = f"http://127.0.0.1:{base_port + 3}"
    env["GATEWAY_URL"] = f"http://127.0.0.1:{base_port + 4}"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def prepare(value, base_port=8000):
    target = checked_target(value)
    if not 1024 <= base_port <= 65531:
        raise ValueError("Base port must be between 1024 and 65531.")
    # exist_ok=False is deliberate: do not reuse an empty directory either.
    # This reservation is atomic and prevents replacing somebody else's data.
    target.mkdir(parents=True, exist_ok=False)
    (target / "INITIALIZING.txt").write_text(
        "Initialization in progress. If this fails, keep this folder for inspection and use a new session name.\n",
        encoding="utf-8",
    )
    for name, module in SERVICES.items():
        result = subprocess.run(
            [sys.executable, "-c", f"import {module}"],
            cwd=ROOT,
            env=environment(target, name, base_port),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
        if result.returncode:
            (target / "initialization-error.log").write_text(result.stdout + result.stderr, encoding="utf-8")
            raise RuntimeError(f"Could not seed {name}. See {target / 'initialization-error.log'}. No existing data was changed.")
    manifest = {
        "format": "bep-nha-demo-session-v1",
        "base_port": base_port,
        "services": {name: {"port": base_port + index, "database": name + ".db"}
                     for index, name in enumerate(SERVICES)},
        "accounts": ["customer1", "kitchen1"],
        "seed": "Service-owned seeds; 6 menu items with 30 portions; no existing directory reused.",
    }
    (target / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    relative = target.relative_to(ROOT).as_posix()
    commands = [
        "BẾP NHÀ — PHIÊN DEMO MỚI",
        "Mở 5 terminal tại thư mục gốc và chạy mỗi lệnh trong một terminal:",
        "",
        *[f'python scripts/reset_demo.py --target-dir "{relative}" --serve {name}' for name in SERVICES],
        "",
        "Dừng mỗi dịch vụ bằng Ctrl+C trong đúng terminal của nó.",
        "Để chạy lại từ dữ liệu gốc, tạo target-dir mới; công cụ không xóa hoặc ghi đè dữ liệu.",
        "Token nội bộ/JWT lấy từ môi trường hoặc giá trị demo mặc định; dùng nhất quán cho cả 5 terminal.",
    ]
    (target / "HUONG_DAN.txt").write_text("\n".join(commands) + "\n", encoding="utf-8")
    (target / "INITIALIZING.txt").unlink()
    return target


def serve(value, name):
    target = checked_target(value)
    manifest = json.loads((target / MANIFEST).read_text(encoding="utf-8"))
    if manifest.get("format") != "bep-nha-demo-session-v1":
        raise ValueError("Target is not a managed demo session.")
    base_port = manifest.get("base_port")
    if type(base_port) is not int or not 1024 <= base_port <= 65531:
        raise ValueError("Invalid base port in session manifest.")
    # Module, filename and port are derived from known constants, never from
    # executable strings supplied through the JSON manifest.
    if name not in SERVICES:
        raise ValueError("Unknown service.")
    if not (target / (name + ".db")).is_file():
        raise ValueError("Session database is missing; use a new session name.")
    command = [sys.executable, "-m", "uvicorn", SERVICES[name] + ":app",
               "--host", "127.0.0.1", "--port", str(base_port + list(SERVICES).index(name))]
    try:
        return subprocess.call(command, cwd=ROOT, env=environment(target, name, base_port))
    except KeyboardInterrupt:
        return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Create a new demo dataset; never delete/reset an existing directory.")
    parser.add_argument("--target-dir", required=True, help="A new directory under .runtime/demo-sessions/.")
    parser.add_argument("--base-port", type=int, default=8000, help="Five sequential ports; only used when preparing a session.")
    parser.add_argument("--serve", choices=tuple(SERVICES), help="Run one service from an already prepared session.")
    args = parser.parse_args(argv)
    try:
        if args.serve:
            return serve(args.target_dir, args.serve)
        target = prepare(args.target_dir, args.base_port)
        print(f"Prepared 5 private SQLite databases in {target}. See HUONG_DAN.txt.")
        return 0
    except (ValueError, OSError, RuntimeError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
