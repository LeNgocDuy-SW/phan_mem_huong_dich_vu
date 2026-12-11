"""Submission collection safeguards; no service or demo database is contacted."""
import json
from pathlib import Path
import re
import shutil
import subprocess

import pytest


ROOT = Path(__file__).resolve().parents[1]
COLLECTION = json.loads((ROOT / "docs/postman_collection.json").read_text(encoding="utf-8"))
ENVIRONMENT = json.loads((ROOT / "docs/postman_environment.json").read_text(encoding="utf-8"))


def script(item, kind):
    return "\n".join("\n".join(event["script"]["exec"]) for event in item.get("event", []) if event["listen"] == kind)


def test_collection_scenarios_can_start_independently_and_have_assertions():
    folders = COLLECTION["item"]
    assert len(folders) == 9
    names = []
    for folder in folders:
        first = folder["item"][0]
        assert first["request"]["url"].endswith("/auth/login")
        assert "_key', pm.variables.replaceIn('{{$guid}}')" in script(first, "prerequest")
        for item in folder["item"]:
            names.append(item["name"])
            assert "pm.test(" in script(item, "test")
            assert "pm.response.to.have.status(" in script(item, "test")
            assert item["request"]["url"].startswith("{{")
    assert len(names) == 73
    assert len(set(names)) == len(names)


def test_business_scenarios_do_not_share_an_order_id_or_replay_key():
    scoped_ids = []
    for folder in COLLECTION["item"]:
        urls = [item["request"]["url"] for item in folder["item"]]
        ids = {match for url in urls for match in re.findall(r"\{\{(\w+_order_id)\}\}", url)}
        assert len(ids) <= 1
        scoped_ids.extend(ids)
    assert len(scoped_ids) == len(set(scoped_ids))
    idem = next(folder for folder in COLLECTION["item"] if folder["name"].startswith("07"))
    creates = [item for item in idem["item"] if item["request"]["method"] == "POST" and item["request"]["url"].endswith("/orders")]
    assert len(creates) == 3
    assert all({h["key"]: h["value"] for h in item["request"]["header"]}["X-Idempotency-Key"] == "{{idem_key}}" for item in creates)
    assert creates[0]["request"]["body"]["raw"] == creates[1]["request"]["body"]["raw"]
    assert creates[2]["request"]["body"]["raw"] != creates[0]["request"]["body"]["raw"]


def test_collection_has_bounded_timeout_reconciliation_and_no_stock_reset():
    timeout = next(folder for folder in COLLECTION["item"] if folder["name"].startswith("04"))
    poll = next(item for item in timeout["item"] if "Tra cứu đến" in item["name"])
    source = script(poll, "test")
    assert "attempts >= 8" in source
    assert "}, 600);" in source
    assert "/reconcile" in source
    assert "/charge" not in source
    assert "pm.sendRequest" in source
    for folder in COLLECTION["item"]:
        for item in folder["item"]:
            if item["request"]["url"].endswith("/stock"):
                assert "status(403)" in script(item, "test")


def test_environment_contains_configuration_not_bearer_tokens():
    config = {entry["key"]: entry for entry in ENVIRONMENT["values"]}
    assert all(config[f"{name}_url"]["value"].startswith("http://localhost:") for name in ("auth", "inventory", "order", "payment", "gateway"))
    assert "customer_token" not in config
    assert "kitchen_token" not in config
    assert config["internal_token"]["type"] == "secret"
    assert "Chỉ chạy trên dữ liệu thử" in COLLECTION["info"]["description"]


def test_runner_parses_all_postman_scripts_without_http():
    node = shutil.which("node")
    if not node:
        pytest.skip("Node.js is optional for the local collection compatibility runner")
    process = subprocess.run([node, "scripts/run_postman_collection.js", "--check"], cwd=ROOT,
                             capture_output=True, text=True, encoding="utf-8", timeout=15)
    assert process.returncode == 0, process.stderr
    result = json.loads(process.stdout)
    assert result["requests"] == 73
    assert result["scripts"] == "syntax valid"
    assert "no HTTP executed" in result["runtime"]
