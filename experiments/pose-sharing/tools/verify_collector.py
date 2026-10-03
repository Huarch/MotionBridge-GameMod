"""Exercise archival with synthetic records and query-only identity checks on this Python process."""
import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
from unittest.mock import patch
import collect_evidence
from collect_evidence import capture, capture_available, live_identity

ROOT = Path(__file__).resolve().parent


def run():
    row = dict(schema="fd-pose-trace/v1", event="sample", pid=123, created=456,
               session=1, thread=7, tick_ms=50, nonce="sample-1",
               anchor_world=dict(pointer="0x1234", index=42, serial=5))
    snapshot = dict(schema="fd-pose-appearance-probe/v1", nonce="sample-1", pid=123,
                    process_created="456", thread=7, exe_sha256="290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d",
                    error="", read_only=True, complete_character_setting=False, role_read=True,
                    customization_read=True, role_id=31, role_name="Galatea", canonical_role_name="Galatea",
                    name_matches_canonical=True,
                    missing=["SuitID", "SuitState", "DIYState", "script_deep_copy_contract", "RoomRolesList_target_setting_and_stat"],
                    customization_arrays=[dict(part=kind, count=0, stride=stride, hex="") for kind, stride in enumerate((8, 2, 20, 8))])
    for name in ("context", "world", "proxy"):
        snapshot[name] = dict(valid=True, index=42, serial=5)
    with TemporaryDirectory(prefix="collector-fixture-", dir=ROOT) as work:
        assert Path(work).resolve().is_relative_to(ROOT.resolve())
        source, output = Path(work) / "source", Path(work) / "captures"
        source.mkdir()
        (source / "trace-events.ndjson").write_text(json.dumps(row) + "\n", encoding="utf-8")
        (source / "appearance-snapshot.json").write_text(json.dumps(snapshot), encoding="utf-8")
        raw_before = {item.name: item.read_bytes() for item in source.iterdir()}
        try:
            capture(source, output, identity_check=lambda pid, created: False)
        except ValueError:
            pass
        else:
            raise AssertionError("archived stale process")
        assert not list(output.glob("process-*"))
        real_read = collect_evidence.bounded_read
        trace_reads = 0
        def unstable_read(path, limit):
            nonlocal trace_reads
            value = real_read(path, limit)
            if Path(path).name == "trace-events.ndjson":
                trace_reads += 1
                if trace_reads == 2:
                    return value + b"\n"
            return value
        with patch.object(collect_evidence, "bounded_read", unstable_read):
            try:
                capture(source, output, identity_check=lambda pid, created: True)
            except ValueError as error:
                assert "Trace changed" in str(error)
            else:
                raise AssertionError("archived changing trace")
        write_bytes = Path.write_bytes
        def interrupted_write(path, value):
            if path.name == "appearance-snapshot.json" and path.parent.name.startswith("pending-sample-"):
                raise OSError("simulated interrupted sample write")
            return write_bytes(path, value)
        with patch.object(Path, "write_bytes", interrupted_write):
            try:
                capture(source, output, identity_check=lambda pid, created: True)
            except OSError:
                pass
            else:
                raise AssertionError("interrupted write fixture did not run")
        assert not list(output.glob("process-*/sample-*"))
        assert not list(output.glob("process-*/pending-sample-*"))
        first = capture(source, output, identity_check=lambda pid, created: pid == 123 and created == 456)
        second = capture(source, output, identity_check=lambda pid, created: True)
        assert first == second and len(list(output.glob("process-*/sample-*"))) == 1
        metadata = dict(schema='fd-pose-metadata-snapshot/v1', nonce='sample-1', pid=123,
                        process_created='456', thread=7, exe_sha256=snapshot['exe_sha256'],
                        world=row['anchor_world'], native_appearance_verified=True,
                        native_trace_sample_verified=True, read_only=True,
                        complete_character_setting=False, original_primary_proven=False, runtime_replacement_verified=False, error='',
                        setting_metadata=dict(schema='fd-local-setting-metadata/v1', read_only=True,
                        no_setting_payload_read=True, complete_character_setting=False),
                        spawn_layout=dict(schema='fd-reflected-spawn-layout/v1', actor_values_read=False,
                        original_primary_proven=False, runtime_replacement_verified=False, classes=[]))
        metadata_file = source / 'metadata-snapshot.json'
        metadata_file.write_text(json.dumps(metadata), encoding='utf-8')
        with_metadata = capture(source, output, identity_check=lambda pid, created: True)
        assert with_metadata['metadata_attached'] and with_metadata['metadata_snapshot_ready']
        assert Path(with_metadata['metadata_archive']).parent == Path(first['sample'])
        assert (Path(first['sample']) / 'metadata/metadata-snapshot.json').read_bytes() == metadata_file.read_bytes()
        metadata['nonce'] = 'old-metadata'
        metadata_file.write_text(json.dumps(metadata), encoding='utf-8')
        rejected_metadata = capture(source, output, identity_check=lambda pid, created: True)
        assert rejected_metadata['getter_snapshot_ready'] and not rejected_metadata['metadata_attached']
        assert 'nonce differs' in rejected_metadata['metadata_error']
        assert json.loads((Path(first['sample']) / 'metadata/metadata-snapshot.json').read_text())['nonce'] == 'sample-1'
        archived_snapshot = Path(first["sample"]) / "appearance-snapshot.json"
        assert archived_snapshot.read_bytes() == raw_before["appearance-snapshot.json"]
        (source / "appearance-snapshot.json").write_text("[]", encoding="utf-8")
        try:
            capture(source, output, identity_check=lambda pid, created: True)
        except ValueError as error:
            assert "JSON object" in str(error)
        else:
            raise AssertionError("accepted nonobject snapshot")
        snapshot["nonce"] = "old-sample"
        (source / "appearance-snapshot.json").write_text(json.dumps(snapshot), encoding="utf-8")
        try:
            capture(source, output, identity_check=lambda pid, created: True)
        except ValueError:
            pass
        else:
            raise AssertionError("accepted uncorrelated snapshot")
        assert (source / "trace-events.ndjson").read_bytes() == raw_before["trace-events.ndjson"]
        assert len(list(output.glob("process-*/sample-*"))) == 1
        (source / "appearance-snapshot.json").unlink()
        (source / "trace-status.txt").write_text('FDPTRACE1 123 1c8 0 1 0 disabled fixture-stop\n')
        import archive_trace_only
        with patch.object(archive_trace_only, 'live_identity', lambda pid, created: pid == 123 and created == 456):
            trace_only = capture_available(source, output)
            assert trace_only['trace_only'] and not trace_only['getter_snapshot_ready']
            report = json.loads((Path(trace_only['sample']) / 'trace-summary.json').read_text())
            assert report['valid_rows'] == 1 and not report['appearance_snapshot_included']
            assert not report['runtime_replacement_verified'] and not report['complete_character_setting']
            assert capture_available(source, output) == trace_only
            (source / "trace-status.txt").write_text('FDPTRACE1 123 1c8 1 1 0 recording fixture-start\n')
            try:
                capture_available(source, output)
            except ValueError as error:
                assert 'Stop this trace' in str(error)
            else:
                raise AssertionError('archived an active trace without appearance')
    kernel = ctypes.WinDLL("kernel32")
    kernel.GetCurrentProcess.restype = wintypes.HANDLE
    kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
    stamps = [wintypes.FILETIME() for _ in range(4)]
    assert kernel.GetProcessTimes(kernel.GetCurrentProcess(), *[ctypes.byref(item) for item in stamps])
    created = (stamps[0].dwHighDateTime << 32) | stamps[0].dwLowDateTime
    assert live_identity(os.getpid(), created, Path(sys.executable))
    assert not live_identity(os.getpid(), created + 1, Path(sys.executable))
    assert not live_identity(os.getpid(), created)
    report = dict(passed=True, game_memory_access=False, runtime_verified=False,
                  checks=["stale process rejected", "coherent sample archived once", "old nonce rejected",
                          "changing trace rejected", "interrupted archive retries without partial sample", "nonobject snapshot rejected",
                          "stopped trace preserved without appearance and never labeled getter success", "active trace-only archive rejected",
                          "late matching metadata attached without rewriting base sample", "stale metadata rejected without discarding valid appearance",
                          "trace source preserved", "query-only PID/creation/executable evidence rejects reuse and wrong image"])
    (ROOT / "collector-verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report))


if __name__ == "__main__":
    run()
