"""Launcher regression tests: no real services are started or stopped."""

import json
from pathlib import Path
import shutil
import signal
import uuid
from unittest.mock import Mock

import pytest

from scripts import start_local as launcher


@pytest.fixture
def isolated_launcher(monkeypatch):
    workspace_runtime = Path(__file__).resolve().parents[1] / ".runtime"
    runtime = workspace_runtime / f"launcher-test-{uuid.uuid4().hex}"
    runtime.mkdir(parents=True)
    monkeypatch.setattr(launcher, "RUNTIME", runtime)
    monkeypatch.setattr(launcher, "PID_FILE", runtime / "local-pids.json")
    monkeypatch.setattr(launcher.importlib.util, "find_spec", lambda name: object())
    monkeypatch.setattr(launcher, "port_available", lambda port: True)
    monkeypatch.setattr(launcher, "process_identity", lambda pid: f"birth-{pid}")
    processes = [Mock(pid=100 + index) for index in range(5)]
    for process in processes:
        process.poll.return_value = None
    spawn = Mock(side_effect=processes)
    monkeypatch.setattr(launcher.subprocess, "Popen", spawn)
    try:
        yield runtime, processes, spawn
    finally:
        assert runtime.resolve().is_relative_to(workspace_runtime.resolve())
        shutil.rmtree(runtime)


def test_start_replaces_stale_legacy_pid_file_after_healthcheck(isolated_launcher, monkeypatch, capsys):
    runtime, processes, spawn = isolated_launcher
    launcher.PID_FILE.write_text(json.dumps([99999]), encoding="utf-8")
    checked_ports = []
    monkeypatch.setattr(launcher, "healthy", lambda port: checked_ports.append(port) or True)

    launcher.start()

    assert checked_ports == list(range(8000, 8005))
    assert spawn.call_count == 5
    assert all(call.kwargs["cwd"] == launcher.ROOT for call in spawn.call_args_list)
    records = json.loads(launcher.PID_FILE.read_text())["processes"]
    assert records == [
        {"pid": process.pid, "identity": f"birth-{process.pid}", "port": port}
        for process, port in zip(processes, range(8000, 8005))
    ]
    assert "all services are healthy" in capsys.readouterr().out


def test_start_rejects_running_demo_before_spawning(isolated_launcher):
    _, _, spawn = isolated_launcher
    launcher.save_records([{"pid": 9, "identity": "birth-9"}])

    with pytest.raises(SystemExit, match="already running"):
        launcher.start()

    spawn.assert_not_called()


def test_start_reports_wrong_python_dependencies_before_spawning(isolated_launcher, monkeypatch):
    _, _, spawn = isolated_launcher
    monkeypatch.setattr(launcher.importlib.util, "find_spec", lambda name: None if name == "uvicorn" else object())

    with pytest.raises(SystemExit, match="Missing dependencies.*uvicorn"):
        launcher.start()

    spawn.assert_not_called()


def test_start_does_not_launch_partial_stack_when_port_is_occupied(isolated_launcher, monkeypatch):
    _, _, spawn = isolated_launcher
    monkeypatch.setattr(launcher, "port_available", lambda port: port != 8002)

    with pytest.raises(SystemExit, match="Ports already in use: 8002"):
        launcher.start()

    spawn.assert_not_called()


def test_failed_start_cleans_up_children_and_never_reports_success(isolated_launcher, capsys):
    _, processes, _ = isolated_launcher
    processes[2].poll.return_value = 1

    with pytest.raises(RuntimeError, match="port 8002 exited"):
        launcher.start()

    assert not launcher.PID_FILE.exists()
    for index, process in enumerate(processes):
        assert process.terminate.called == (index != 2)
        process.wait.assert_called_once_with(timeout=5)
    assert "Started ports" not in capsys.readouterr().out


def test_health_timeout_does_not_report_success(isolated_launcher, monkeypatch):
    _, processes, _ = isolated_launcher
    monkeypatch.setattr(launcher.time, "monotonic", Mock(side_effect=[0, 0, 31]))
    monkeypatch.setattr(launcher.time, "sleep", Mock())
    monkeypatch.setattr(launcher, "healthy", lambda port: port != 8003)

    with pytest.raises(RuntimeError, match="ports 8003"):
        launcher.wait_for_services(processes)


def test_stop_ignores_pid_reused_by_another_process(isolated_launcher, monkeypatch):
    launcher.save_records([{"pid": 9, "identity": "old-birth-9"}])
    kill = Mock()
    monkeypatch.setattr(launcher.os, "kill", kill)

    launcher.stop()

    kill.assert_not_called()
    assert not launcher.PID_FILE.exists()


def test_stop_never_kills_unverified_legacy_pid_numbers(isolated_launcher, monkeypatch):
    launcher.PID_FILE.write_text(json.dumps([9, 10]), encoding="utf-8")
    kill = Mock()
    monkeypatch.setattr(launcher.os, "kill", kill)

    launcher.stop()

    kill.assert_not_called()
    assert not launcher.PID_FILE.exists()


def test_stop_terminates_verified_process_only(isolated_launcher, monkeypatch):
    launcher.save_records([{"pid": 9, "identity": "birth-9"}])
    monkeypatch.setattr(launcher, "process_identity", Mock(side_effect=["birth-9", None]))
    kill = Mock()
    monkeypatch.setattr(launcher.os, "kill", kill)

    launcher.stop()

    kill.assert_called_once_with(9, signal.SIGTERM)
    assert not launcher.PID_FILE.exists()


def test_stop_retains_records_when_verified_process_does_not_exit(isolated_launcher, monkeypatch):
    record = {"pid": 9, "identity": "birth-9"}
    launcher.save_records([record])
    monkeypatch.setattr(launcher.os, "kill", Mock(side_effect=PermissionError("denied")))
    monkeypatch.setattr(launcher.time, "monotonic", Mock(side_effect=[0, 11]))

    with pytest.raises(SystemExit, match="PID records were retained"):
        launcher.stop()

    assert launcher.load_records() == [record]


def test_corrupt_pid_file_is_reported_without_starting_or_killing(isolated_launcher, monkeypatch):
    _, _, spawn = isolated_launcher
    launcher.PID_FILE.write_text("broken", encoding="utf-8")
    kill = Mock()
    monkeypatch.setattr(launcher.os, "kill", kill)

    with pytest.raises(SystemExit, match="Cannot read"):
        launcher.start()
    with pytest.raises(SystemExit, match="Cannot read"):
        launcher.stop()

    spawn.assert_not_called()
    kill.assert_not_called()
