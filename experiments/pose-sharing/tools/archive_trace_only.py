"""Preserve a stopped current-game trace even when appearance sampling failed."""
from pathlib import Path
import argparse
import hashlib
import json
import re
from tempfile import TemporaryDirectory
from collect_evidence import ROOT, SOURCE, bounded_read, live_identity, now, atomic_json
from summarize_trace import summarize


def archive(source=SOURCE, output=ROOT / 'captures'):
    source, output = Path(source), Path(output)
    status = bounded_read(source / 'trace-status.txt', 1024).decode('ascii').strip()
    match = re.fullmatch(r'FDPTRACE1 (\d+) ([0-9a-f]+) ([01]) (\d+) (\d+) ([A-Za-z0-9_]+) ([A-Za-z0-9_-]+)', status)
    if not match or match[3] != '0':
        raise ValueError('Stop this trace with Ctrl+Alt+F6 before archiving')
    pid, created = int(match[1]), int(match[2], 16)
    trace = bounded_read(source / 'trace-events.ndjson', 20 * 1024 * 1024)
    if not trace or bounded_read(source / 'trace-events.ndjson', 20 * 1024 * 1024) != trace:
        raise ValueError('Trace empty or changed; retry after recording stops')
    if bounded_read(source / 'trace-status.txt', 1024).decode('ascii').strip() != status:
        raise ValueError('Trace state changed during read')
    if not live_identity(pid, created):
        raise ValueError('Trace process is not the currently live supported game')
    process_dir = output / f'process-{pid}-{created}'
    process_dir.mkdir(parents=True, exist_ok=True)
    digest = hashlib.sha256(trace).hexdigest()
    target = process_dir / ('trace-only-' + digest)
    if target.exists():
        return json.loads((target / 'trace-summary.json').read_text(encoding='utf-8'))
    with TemporaryDirectory(prefix='pending-trace-', dir=process_dir) as staging:
        staging = Path(staging)
        assert staging.resolve().is_relative_to(process_dir.resolve())
        trace_file = staging / 'trace-events.ndjson'
        trace_file.write_bytes(trace)
        result = summarize(trace_file)
        identities = result['process_sessions']
        if result['invalid_rows'] or len(identities) != 1 or identities[0][:2] != [pid, created]:
            raise ValueError('Trace contains invalid or mixed process/session records')
        result.update(input=str(target / 'trace-events.ndjson'), archived_at=now(),
                      trace_sha256=digest, recording_stopped=True, live_process_identity_verified=True,
                      appearance_snapshot_included=False, getter_snapshot_ready=False,
                      complete_character_setting=False, runtime_replacement_verified=False,
                      archive=str(target))
        atomic_json(staging / 'trace-summary.json', result)
        (staging / 'trace-status.txt').write_text(status + '\n', encoding='ascii')
        staging.rename(target)
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=SOURCE)
    parser.add_argument('--out', type=Path, default=ROOT / 'captures')
    args = parser.parse_args()
    print(json.dumps(archive(args.source, args.out), ensure_ascii=False, indent=2))
