"""Check the wire contract shared by the three source editions."""

import json
import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EDITIONS = ("fallen-doll-demo", "fallen-doll-playtest", "fallen-doll-legacy049")
STREAM = Path("fd_tcode_probe/Scripts/fd_tcode/core/skeleton_stream.lua")


def function_body(source: str, name: str, next_name: str) -> str:
    match = re.search(
        rf"local function {name}\b(.*?)\nlocal function {next_name}\b",
        source,
        flags=re.DOTALL,
    )
    if not match:
        raise AssertionError(f"missing {name} before {next_name}")
    return match.group(1)


def json_format(body: str, values: tuple) -> dict:
    match = re.search(r"'(\{[^\n]*\})'", body)
    if not match:
        raise AssertionError("missing JSON format")
    format_string = match.group(1)
    assert len(re.findall(r"%[ds]", format_string)) == len(values)
    return json.loads(format_string % values)


class SkeletonFrameProtocolTest(unittest.TestCase):
    def test_all_editions_have_parseable_complete_frames_and_states(self):
        for edition in EDITIONS:
            with self.subTest(edition=edition):
                source = (ROOT / edition / STREAM).read_text(encoding="utf-8")
                participant = json_format(
                    function_body(source, "packet_json", "write_packet"),
                    ("model", "key", 1000, "session", 1, 1000, 2, 0, 0, "", "{}"),
                )
                end = json_format(
                    function_body(source, "frame_end_json", "write_empty_frame"),
                    ("session", 1, 1000, 1000, 2, "active", "", "demo-ue4.25", "standard", "fd-tcode-lua-test"),
                )

                self.assertEqual(participant["type"], "skeleton_binary")
                self.assertTrue({
                    "timestampMs", "sessionId", "frameSequence", "sampleUnixMs",
                    "clockKind", "frameParticipantCount", "frameIndex", "bones", "trailer",
                }.issubset(participant))
                self.assertEqual(participant["clockKind"], "wall_seconds")
                self.assertEqual(end["type"], "skeleton_frame_end")
                self.assertTrue({
                    "timestampMs", "sessionId", "frameSequence", "sampleUnixMs",
                    "clockKind", "participantCount", "state", "reason", "edition",
                    "runtimeVariant", "exporterVersion",
                }.issubset(end))
                self.assertEqual(end["clockKind"], "wall_seconds")

                empty = function_body(source, "write_empty_frame", "stop_internal")
                self.assertIn("flush_packets()", empty)
                self.assertIn('write_empty_frame("inactive", hanime.reason)', source)
                self.assertIn('write_empty_frame("waiting", sample_error)', source)
                self.assertIn('write_empty_frame("stopped", reason)', source)
                self.assertIn("frame_index - 1", source)
                self.assertIn("write_packet(frame_end_json(frame,", source)


if __name__ == "__main__":
    unittest.main()
