"""Validate the latest appearance artifact against an independently recorded trace sample."""
import argparse
import json
from pathlib import Path
from summarize_trace import summarize
try:
    from inspect_appearance_snapshot import validate
except ModuleNotFoundError:
    from appearance.read_snapshot import validate


def correlate(trace, snapshot):
    if Path(snapshot).stat().st_size > 32768:
        raise ValueError("Appearance snapshot exceeds size limit")
    data = json.loads(Path(snapshot).read_text(encoding="utf-8"))
    samples = summarize(trace)["samples"]
    matches = [item for item in samples if item["nonce"] == data.get("nonce")]
    if len(matches) != 1:
        raise ValueError("Snapshot must match exactly one trace sample nonce")
    sample = matches[0]
    result = validate(data, sample["nonce"], sample["pid"], sample["created"])
    if result["getter_snapshot_ready"]:
        if data["thread"] != sample["thread"]:
            raise ValueError("Appearance and trace sampling threads differ")
        anchor, world = sample["anchor_world"], data["world"]
        if not isinstance(anchor, dict) or any(anchor.get(key) != world.get(key) for key in ("index", "serial")):
            raise ValueError("Appearance and trace worlds differ")
    result["same_trace_sample"] = True
    result["trace_sample_metadata"] = sample
    result["runtime_replacement_verified"] = False
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("snapshot", type=Path)
    args = parser.parse_args()
    print(json.dumps(correlate(args.trace, args.snapshot), ensure_ascii=False, indent=2))
