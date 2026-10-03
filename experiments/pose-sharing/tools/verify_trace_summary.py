"""Check mixed-session/corrupt/truncated trace handling using synthetic records."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from summarize_trace import summarize

ROOT = Path(__file__).resolve().parent


def row(event, call=1, session=1, **extra):
    return dict(schema="fd-pose-trace/v1", pid=123, created=456, session=session,
                thread=7, depth=1, event=event, call=call, **extra)


def run():
    records = [
        row("pre", function_name="CreatePreview", scope="bound_manager"),
        row("post"),
        row("pre", 2, function_name="ReceiveTick", scope="observed_unattributed"),
        row("pre", 2, 2, function_name="GenerateCharacter", scope="observed_unattributed"),
        row("pair_mismatch", 2, 2),
        row("post", 99),
        row("sample", nonce="manual-1", tick_ms=50),
        {"schema": "wrong"},
    ]
    with TemporaryDirectory(prefix="summary-fixture-", dir=ROOT) as work:
        trace = Path(work) / "trace.ndjson"
        trace.write_text("\n".join(json.dumps(item) for item in records) + '\n{"truncated":', encoding="utf-8")
        result = summarize(trace)
    assert result["paired_calls"] == 1
    assert result["unclosed_calls"] == 1
    assert result["mismatched_pairs"] == 1
    assert result["orphan_post_calls"] == 1
    assert result["invalid_rows"] == 2
    assert len(result["process_sessions"]) == 2
    assert result["samples"][0]["nonce"] == "manual-1"
    assert result["can_choose_runtime_write_hook"] is False
    report = {"passed": True, "scope": "offline_synthetic_trace_handling", "runtime_verified": False,
              "checks": ["mixed sessions do not cross-match", "truncated/invalid rows counted",
                         "mismatch/orphan/unclosed calls retained", "does not infer script/spawn coverage"]}
    (ROOT / "summary-verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report))


if __name__ == "__main__":
    run()
