"""Reject snapshots from another sample, process, thread, or recycled world."""
from copy import deepcopy
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from correlate_snapshot import correlate

ROOT = Path(__file__).resolve().parent


def run():
    trace_row = dict(schema="fd-pose-trace/v1", event="sample", pid=123, created=456,
                     session=1, thread=7, tick_ms=50, nonce="sample-1",
                     anchor_world=dict(pointer="0x1234", index=42, serial=5))
    snapshot = dict(schema="fd-pose-appearance-probe/v1", nonce="sample-1", pid=123,
                    process_created="456", thread=7, exe_sha256="290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d",
                    error="", read_only=True, complete_character_setting=False, role_read=True,
                    customization_read=True, role_id=31, role_name="Gala", canonical_role_name="Galatea",
                    name_matches_canonical=False,
                    missing=["SuitID", "SuitState", "DIYState", "script_deep_copy_contract", "RoomRolesList_target_setting_and_stat"],
                    customization_arrays=[dict(part=kind, count=0, stride=stride, hex="")
                                          for kind, stride in enumerate((8, 2, 20, 8))])
    for name in ("context", "world", "proxy"):
        snapshot[name] = dict(valid=True, index=42, serial=5)
    checks = []
    with TemporaryDirectory(prefix="correlation-fixture-", dir=ROOT) as work:
        assert Path(work).resolve().is_relative_to(ROOT.resolve())
        trace, artifact = Path(work) / "trace.ndjson", Path(work) / "snapshot.json"
        trace.write_text(json.dumps(trace_row) + "\n", encoding="utf-8")
        artifact.write_text(json.dumps(snapshot), encoding="utf-8")
        result = correlate(trace, artifact)
        assert result["getter_snapshot_ready"] and result["same_trace_sample"]
        assert not result["complete_character_setting"] and not result["runtime_replacement_verified"]
        checks.append("same sample can report getter readiness without claiming a complete setting")
        for key, value in (("nonce", "old-sample"), ("pid", 999), ("process_created", "999"),
                           ("thread", 8), ("world", dict(valid=True, index=42, serial=6))):
            changed = deepcopy(snapshot)
            changed[key] = value
            artifact.write_text(json.dumps(changed), encoding="utf-8")
            try:
                correlate(trace, artifact)
            except ValueError:
                checks.append("reject mismatched " + key)
            else:
                raise AssertionError("accepted mismatched " + key)
    report = dict(passed=True, runtime_verified=False, scope="synthetic artifact correlation", checks=checks)
    (ROOT / "correlation-verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report))


if __name__ == "__main__":
    run()
