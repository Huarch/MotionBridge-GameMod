"""Archive diagnostic files. Query process identity only; never read/write game memory."""
import argparse
import ctypes
from ctypes import wintypes
from datetime import datetime, timezone, timedelta
import hashlib
import json
import math
import os
from pathlib import Path
import re
from tempfile import TemporaryDirectory
import time
import uuid
from correlate_snapshot import correlate

ROOT = Path(__file__).resolve().parent
GAME = Path(r"D:\SteamLibrary\steamapps\common\Operation Lovecraft Fallen Doll Playtest")
EXE = GAME / "Paralogue/Binaries/Win64/Paralogue-Win64-Shipping.exe"
SOURCE = GAME / "Paralogue/Binaries/Win64/ue4ss/Mods/fd_pose_trace/Scripts"
HKT = timezone(timedelta(hours=8), "Asia/Hong_Kong")


def now():
    return datetime.now(HKT).isoformat(timespec="seconds")


def atomic_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")
    temporary.replace(path)


def bounded_read(path, limit):
    with Path(path).open("rb") as stream:
        data = stream.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Diagnostic file exceeds size limit")
    return data


def live_identity(pid, created, expected_exe=EXE):
    if type(pid) is not int or pid <= 0 or type(created) is not int or created <= 0:
        return False
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
    kernel.QueryFullProcessImageNameW.argtypes = [wintypes.HANDLE, wintypes.DWORD, wintypes.LPWSTR, ctypes.POINTER(wintypes.DWORD)]
    # PROCESS_QUERY_LIMITED_INFORMATION only. No VM_READ/VM_WRITE/thread rights.
    handle = kernel.OpenProcess(0x1000, False, pid)
    if not handle:
        return False
    try:
        stamps = [wintypes.FILETIME() for _ in range(4)]
        if not kernel.GetProcessTimes(handle, *[ctypes.byref(item) for item in stamps]):
            return False
        actual = (stamps[0].dwHighDateTime << 32) | stamps[0].dwLowDateTime
        if stamps[1].dwHighDateTime or stamps[1].dwLowDateTime:
            return False
        buffer = ctypes.create_unicode_buffer(32768)
        size = wintypes.DWORD(len(buffer))
        if not kernel.QueryFullProcessImageNameW(handle, 0, buffer, ctypes.byref(size)):
            return False
        return actual == created and os.path.normcase(str(Path(buffer.value).resolve())) == os.path.normcase(str(Path(expected_exe).resolve()))
    finally:
        kernel.CloseHandle(handle)


def attach_metadata(source, sample_dir, appearance, correlation):
    from validate_metadata_snapshot import decode, validate, LIMIT
    source_file = Path(source) / 'metadata-snapshot.json'
    missing = dict(metadata_snapshot_ready=False, metadata_attached=False)
    if correlation['getter_snapshot_ready'] is not True:
        return missing
    try:
        raw = bounded_read(source_file, LIMIT)
        if bounded_read(source_file, LIMIT) != raw:
            raise ValueError('Metadata changed during archive read; retry')
        validation = validate(decode(raw), appearance, correlation['trace_sample_metadata'], correlation)
        target = Path(sample_dir) / 'metadata'
        if target.exists():
            if (target / 'metadata-snapshot.json').read_bytes() != raw:
                raise ValueError('Archived metadata nonce reused with different content')
        else:
            with TemporaryDirectory(prefix='pending-metadata-', dir=sample_dir) as staging:
                staging = Path(staging)
                assert staging.resolve().is_relative_to(Path(sample_dir).resolve())
                (staging / 'metadata-snapshot.json').write_bytes(raw)
                atomic_json(staging / 'metadata-validation.json', dict(archived_at=now(),
                            metadata_sha256=hashlib.sha256(raw).hexdigest(), validation=validation))
                staging.rename(target)
        return dict(metadata_attached=True, metadata_archive=str(target.resolve()),
                    metadata_snapshot_ready=validation['metadata_snapshot_ready'],
                    metadata_error=validation['error'])
    except FileNotFoundError:
        return missing
    except (OSError, ValueError, KeyError, TypeError) as error:
        return dict(metadata_snapshot_ready=False, metadata_attached=False, metadata_error=str(error)[:250])


def capture(source, output, identity_check=live_identity):
    source, output = Path(source), Path(output)
    snapshot = bounded_read(source / "appearance-snapshot.json", 32768)
    data = json.loads(snapshot)
    if not isinstance(data, dict):
        raise ValueError("Snapshot must be a JSON object")
    nonce = data.get("nonce", "")
    if not isinstance(nonce, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", nonce):
        raise ValueError("Invalid sample nonce")
    trace = bounded_read(source / "trace-events.ndjson", 20 * 1024 * 1024)
    if bounded_read(source / "trace-events.ndjson", 20 * 1024 * 1024) != trace:
        raise ValueError("Trace changed during archive read; retry")
    if bounded_read(source / "appearance-snapshot.json", 32768) != snapshot:
        raise ValueError("Snapshot changed during archive read; retry")
    output.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="pending-", dir=output) as work:
        assert Path(work).resolve().is_relative_to(output.resolve())
        trace_file, snapshot_file = Path(work) / "trace.ndjson", Path(work) / "snapshot.json"
        trace_file.write_bytes(trace)
        snapshot_file.write_bytes(snapshot)
        result = correlate(trace_file, snapshot_file)
    if not identity_check(result["pid"], int(result["process_created"])):
        raise ValueError("Sample process is not the currently live supported game")
    process_dir = output / f"process-{result['pid']}-{result['process_created']}"
    sample_dir = process_dir / ("sample-" + nonce)
    process_dir.mkdir(parents=True, exist_ok=True)
    if sample_dir.exists() and (sample_dir / "appearance-snapshot.json").read_bytes() != snapshot:
        raise ValueError("Archived nonce reused with different snapshot content")
    # Preserve each coherent sample once; update the latest trace for this process.
    latest = process_dir / "latest-trace.ndjson"
    trace_hash = hashlib.sha256(trace).hexdigest()
    if not latest.exists() or hashlib.sha256(latest.read_bytes()).hexdigest() != trace_hash:
        temporary = process_dir / "latest-trace.ndjson.tmp"
        temporary.write_bytes(trace)
        temporary.replace(latest)
    if not sample_dir.exists():
        with TemporaryDirectory(prefix="pending-sample-", dir=process_dir) as staging:
            staging = Path(staging)
            assert staging.resolve().is_relative_to(process_dir.resolve())
            (staging / "trace-events.ndjson").write_bytes(trace)
            (staging / "appearance-snapshot.json").write_bytes(snapshot)
            atomic_json(staging / "capture.json", dict(captured_at=now(), live_process_identity_verified=True,
                    trace_sha256=trace_hash, snapshot_sha256=hashlib.sha256(snapshot).hexdigest(),
                    game_memory_access=False, validation=result))
            staging.rename(sample_dir)
    response = {"sample": str(sample_dir.resolve()), "nonce": nonce,
                "getter_snapshot_ready": result["getter_snapshot_ready"], "complete_character_setting": False}
    response.update(attach_metadata(source, sample_dir, data, result))
    from archive_setting_values import attach
    response.update(attach(source, sample_dir, data, result))
    return response


def capture_available(source, output):
    try:
        return capture(source, output)
    except FileNotFoundError as error:
        if not error.filename or Path(error.filename).name != 'appearance-snapshot.json':
            raise
        # A stopped trace remains useful when the appearance binding failed.
        from archive_trace_only import archive
        result = archive(source, output)
        return dict(sample=result['archive'], nonce='trace-only-' + result['trace_sha256'][:32],
                    trace_only=True, getter_snapshot_ready=False, complete_character_setting=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--out", type=Path, default=ROOT / "captures")
    parser.add_argument("--watch", action="store_true")
    parser.add_argument("--stop", action="store_true")
    parser.add_argument("--timeout", type=float, default=3600)
    parser.add_argument("--interval", type=float, default=1)
    args = parser.parse_args()
    if not math.isfinite(args.interval) or not math.isfinite(args.timeout) or args.interval < 0.2 or not 0 < args.timeout <= 43200:
        parser.error("Interval >= 0.2 seconds and timeout in (0, 43200] required")
    state_path, stop_path = args.out / "collector-state.json", args.out / "collector-stop.json"
    if args.stop:
        state = json.loads(state_path.read_text(encoding="utf-8"))
        atomic_json(stop_path, {"run_id": state["run_id"]})
        print("Stop requested for this collector instance")
        return
    run_id = uuid.uuid4().hex
    started, last, result = time.monotonic(), None, None
    try:
        while True:
            reason = "waiting_for_samples"
            try:
                result = capture_available(args.source, args.out)
                reason = "sample_archived"
                if result != last:
                    print(json.dumps(result, ensure_ascii=False), flush=True)
                    last = result
            except (OSError, ValueError, KeyError, TypeError) as error:
                reason = str(error)[:250]
            atomic_json(state_path, {"run_id": run_id, "pid": os.getpid(), "running": bool(args.watch),
                        "updated_at": now(), "reason": reason, "last_sample": last,
                        "game_memory_access": False, "runtime_replacement_verified": False})
            if not args.watch:
                break
            if stop_path.exists():
                try:
                    if json.loads(stop_path.read_text(encoding="utf-8")).get("run_id") == run_id:
                        break
                except (OSError, ValueError):
                    pass
            if time.monotonic() - started >= args.timeout:
                break
            time.sleep(args.interval)
    finally:
        atomic_json(state_path, {"run_id": run_id, "pid": os.getpid(), "running": False,
                    "updated_at": now(), "reason": "collector_finished", "last_sample": last,
                    "game_memory_access": False, "runtime_replacement_verified": False})


if __name__ == "__main__":
    main()
