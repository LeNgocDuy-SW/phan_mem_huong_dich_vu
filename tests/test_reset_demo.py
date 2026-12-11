"""Fresh demo-session safety checks; no live services or demo databases touched."""

from pathlib import Path
import json
import shutil
import uuid
from unittest.mock import Mock

import pytest

from scripts import reset_demo


@pytest.fixture
def workspace(monkeypatch):
    target = Path(__file__).resolve().parents[1] / ".runtime" / ("reset-test-" + uuid.uuid4().hex)
    target.mkdir(parents=True)
    monkeypatch.setattr(reset_demo, "ROOT", target)
    monkeypatch.setattr(reset_demo, "SESSIONS", target / ".runtime" / "demo-sessions")
    yield target
    assert target.resolve().is_relative_to(Path(__file__).resolve().parents[1] / ".runtime")
    shutil.rmtree(target)


@pytest.mark.parametrize("path", [".", ".runtime", "services", "../outside", ".runtime/demo-sessions"])
def test_rejects_non_session_targets(workspace, path):
    with pytest.raises(ValueError):
        reset_demo.checked_target(path)


def test_existing_directory_is_never_reused_or_modified(workspace, monkeypatch):
    target = reset_demo.SESSIONS / "existing"
    target.mkdir(parents=True)
    sentinel = target / "auth.db"
    sentinel.write_bytes(b"existing demo data")
    spawn = Mock()
    monkeypatch.setattr(reset_demo.subprocess, "run", spawn)
    with pytest.raises(FileExistsError):
        reset_demo.prepare(target)
    assert sentinel.read_bytes() == b"existing demo data"
    spawn.assert_not_called()


def test_new_session_seeds_five_private_databases(workspace, monkeypatch):
    calls = []

    def seed(command, **kwargs):
        calls.append((command, kwargs))
        path = Path(kwargs["env"]["DATABASE_URL"].removeprefix("sqlite:///"))
        path.write_bytes(b"seeded")
        return Mock(returncode=0)

    monkeypatch.setattr(reset_demo.subprocess, "run", seed)
    target = reset_demo.prepare(".runtime/demo-sessions/first", 9100)
    assert len(calls) == 5
    assert sorted(p.name for p in target.glob("*.db")) == ["auth.db", "gateway.db", "inventory.db", "order.db", "payment.db"]
    assert all(Path(kwargs["env"]["DATABASE_URL"].removeprefix("sqlite:///")).parent == target for _, kwargs in calls)
    assert all(kwargs["env"]["PAYMENT_URL"] == "http://127.0.0.1:9103" for _, kwargs in calls)
    manifest = json.loads((target / reset_demo.MANIFEST).read_text(encoding="utf-8"))
    assert manifest["services"]["gateway"]["port"] == 9104
    assert "--serve auth" in (target / "HUONG_DAN.txt").read_text(encoding="utf-8")
    assert not (target / "INITIALIZING.txt").exists()


def test_seed_failure_keeps_new_folder_for_diagnosis(workspace, monkeypatch):
    monkeypatch.setattr(reset_demo.subprocess, "run", lambda *a, **kw: Mock(returncode=1, stdout="", stderr="missing dependency"))
    target = reset_demo.SESSIONS / "failed"
    with pytest.raises(RuntimeError, match="Could not seed auth"):
        reset_demo.prepare(target)
    assert (target / "INITIALIZING.txt").exists()
    assert not (target / reset_demo.MANIFEST).exists()
    assert "missing dependency" in (target / "initialization-error.log").read_text(encoding="utf-8")


@pytest.mark.parametrize("port", [1023, 65532, -1])
def test_invalid_base_port_does_not_create_target(workspace, port):
    target = reset_demo.SESSIONS / "invalid"
    with pytest.raises(ValueError):
        reset_demo.prepare(target, port)
    assert not target.exists()


def test_serve_uses_only_known_module_and_own_database(workspace, monkeypatch):
    target = reset_demo.SESSIONS / "serve"
    target.mkdir(parents=True)
    (target / reset_demo.MANIFEST).write_text(json.dumps({"format": "bep-nha-demo-session-v1", "base_port": 9400}), encoding="utf-8")
    (target / "payment.db").touch()
    call = Mock(return_value=0)
    monkeypatch.setattr(reset_demo.subprocess, "call", call)
    assert reset_demo.serve(target, "payment") == 0
    args, kwargs = call.call_args
    assert args[0][-1] == "9403"
    assert "services.payment_service.app.main:app" in args[0]
    assert kwargs["env"]["DATABASE_URL"].endswith("/payment.db")
