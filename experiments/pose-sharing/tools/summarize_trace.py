"""Summarize observed ProcessEvent records; do not infer AngelScript coverage."""
import argparse
from collections import Counter
import json
from pathlib import Path


def summarize(path):
    path = Path(path)
    if path.stat().st_size > 20 * 1024 * 1024:
        raise ValueError("Input exceeds the diagnostic trace size limit")
    events, functions, scopes = Counter(), Counter(), Counter()
    pending, paired, invalid, duplicate, mismatched, orphan = {}, 0, 0, 0, 0, 0
    sessions, samples, rows = set(), [], 0
    with path.open(encoding="utf-8") as stream:
        for number, line in enumerate(stream, 1):
            if not line.strip():
                continue
            try:
                row = json.loads(line)
                if row.get("schema") != "fd-pose-trace/v1":
                    raise ValueError("schema")
                identity = (int(row["pid"]), int(row["created"]), int(row["session"]))
                event = row["event"]
                if not isinstance(event, str):
                    raise ValueError("event")
                if event in ("pre", "post", "pair_mismatch"):
                    key = identity + (int(row["thread"]), int(row["call"]))
                    depth = int(row["depth"])
            except (ValueError, TypeError, KeyError, AttributeError):
                invalid += 1
                continue
            rows += 1
            sessions.add(identity)
            events[event] += 1
            if event == "pre":
                if key in pending:
                    duplicate += 1
                pending[key] = depth
                functions[str(row.get("function_name", "unknown"))] += 1
                scopes[str(row.get("scope", "unknown"))] += 1
            elif event in ("post", "pair_mismatch"):
                prior = pending.pop(key, None)
                if prior is None:
                    orphan += 1
                elif prior != depth or event == "pair_mismatch":
                    mismatched += 1
                else:
                    paired += 1
            elif event == "sample":
                samples.append({"line": number, "nonce": row.get("nonce"),
                                "pid": identity[0], "created": identity[1], "thread": row.get("thread"),
                                "session": row["session"], "tick_ms": row.get("tick_ms"),
                                "anchor_world": row.get("anchor_world")})
    return {
        "input": str(path.resolve()), "valid_rows": rows, "invalid_rows": invalid,
        "process_sessions": [list(item) for item in sorted(sessions)],
        "events": dict(events), "observed_function_counts": dict(functions.most_common()),
        "pre_scope_counts": dict(scopes), "paired_calls": paired,
        "unclosed_calls": len(pending), "duplicate_pre_calls": duplicate,
        "mismatched_pairs": mismatched, "orphan_post_calls": orphan,
        "samples": samples, "can_choose_runtime_write_hook": False,
        "limitations": [
            "Only observed engine ProcessEvent calls are described.",
            "A paired call does not prove AngelScript CALL/CALLINTF or native SpawnActor coverage.",
            "Observed_unattributed actors are not proven to belong to the local player or primary slot.",
            "No returned card array, complete appearance snapshot, or animation compatibility is verified.",
            "Rate limits and trace stop may leave incomplete pairs; missing events are not proof of absent calls.",
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    result = summarize(args.trace)
    rendered = json.dumps(result, ensure_ascii=False, indent=2)
    if args.out:
        if args.out.resolve() == args.trace.resolve():
            raise ValueError("Output must not overwrite the trace")
        args.out.write_text(rendered + "\n", encoding="utf-8")
    else:
        print(rendered)


if __name__ == "__main__":
    main()
