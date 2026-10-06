"""Run real edition Lua modules against a mock UE callback and capture NDJSON."""

import argparse
import json
import sys
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--output-dir", type=Path)
parser.add_argument("--lupa-dir", type=Path)
args = parser.parse_args()
if args.lupa_dir:
    sys.path.insert(0, str(args.lupa_dir))
try:
    from lupa import LuaRuntime
except ImportError as error:
    raise SystemExit("Install lupa (or pass --lupa-dir to an installed copy)") from error

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = args.output_dir or Path(tempfile.mkdtemp(prefix="fd-frame-fixtures-"))
OUTPUT.mkdir(parents=True, exist_ok=True)

for edition, game_edition, variant in (
    ("fallen-doll-demo", "demo-ue4.25", "standard"),
    ("fallen-doll-playtest", "playtest-ue5", "standard"),
    ("fallen-doll-legacy049", "demo-ue4.25", "legacy-0.49"),
):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(
        r'''
        output_lines = {}
        spool_bytes = 0
        seek_count = 0
        open_fail_count = 0
        phase = "active"
        fail_write = false
        fail_flush = false
        sample_callback = nil
        os.execute = function() return true end
        io.open = function(path, mode)
            if open_fail_count > 0 then
                open_fail_count = open_fail_count - 1
                return nil, "mock open failure"
            end
            if mode == "w" then
                output_lines = {}
                spool_bytes = 0
            end
            return {
                write = function(self, line, newline)
                    if fail_write then
                        fail_write = false
                        return nil, "disk full"
                    end
                    table.insert(output_lines, line)
                    spool_bytes = spool_bytes + #line + #(newline or "")
                    return self
                end,
                flush = function(self)
                    if fail_flush then
                        fail_flush = false
                        return nil, "disk full"
                    end
                    return true
                end,
                close = function(self) return true end,
                seek = function(self, where)
                    assert(where == "end")
                    assert(#output_lines > 0 and string.find(output_lines[#output_lines],
                        '"type":"skeleton_frame_end"', 1, true))
                    seek_count = seek_count + 1
                    return spool_bytes
                end,
            }
        end
        LoopInGameThreadWithDelay = function(interval, callback)
            sample_callback = callback
            return 1
        end
        CancelDelayedAction = function() end
        local function bone(x, y, z, rotation)
            return {position = {x, y, z}, rotation = rotation or {0, 0, 0, 1}}
        end
        local function participant(key, index)
            local result = {
                model_name = key,
                stable_key = key,
                role = index == 1 and "reference" or "target",
                role_index = index,
                participant_slot = index == 1 and "reference:1" or "target:1",
                motion_contract_kind = "fixture",
            }
            if index == 1 then
                result.bone_names = {"Penis01", "Penis02", "Penis09", "M_Hips", "M_Spine1", "L_Thigh", "R_Thigh"}
                result.bones = {
                    Penis01 = bone(0, 0, 0), Penis02 = bone(0, 100, 0),
                    Penis09 = bone(0, 100, 0), M_Hips = bone(0, 0, 0),
                    M_Spine1 = bone(0, 0, 100),
                    L_Thigh = bone(-20, 0, -20), R_Thigh = bone(20, 0, -20),
                }
                result.direct_geometry = {
                    source = "fixture", deviceOutput = "enabled",
                    referenceOriginBone = "Penis01", referenceDirectionBone = "Penis02",
                    referenceTipBone = "Penis09", referenceSupportBone = "M_Hips",
                    referencePlane = {
                        mode = "pelvis", centerBone = "M_Hips",
                        forwardBone = "M_Spine1", leftBone = "L_Thigh", rightBone = "R_Thigh",
                    },
                    l0Normalization = "activity_window", l0MinMeters = 0, l0MaxMeters = 1,
                    targetSemantic = "vaginal",
                    targetBasis = {up = "-local_y", right = "+local_z"},
                    outputAxes = {"L0", "L1", "L2", "R0", "R1", "R2"},
                }
            else
                result.bone_names = {"M_Gen", "M_Clit", "L_Labia", "R_Labia"}
                result.bones = {
                    M_Gen = bone(0, 50, 0, {0, 0.7071067811865476, 0, -0.7071067811865476}),
                    M_Clit = bone(0, 50, 10),
                    L_Labia = bone(-10, 50, 0), R_Labia = bone(10, 50, 0),
                }
                result.contact_bone_names = {"M_Gen"}
                result.target_frames = {{
                    mode = "plane_normal", translationMode = "",
                    sourceBone = "M_Gen", originBone = "M_Gen", forwardBone = "M_Clit",
                    leftBone = "L_Labia", rightBone = "R_Labia",
                }}
            end
            return result
        end
        package.preload["fd_tcode.config"] = function()
            return {
                version = "test",
                skeleton_spool_path = "fixture.ndjson",
                skeleton_sample_interval_ms = 1,
                hanime_poll_interval_ms = 1,
                skeleton_spool_flush_interval_frames = 2,
                skeleton_log_interval_frames = 100,
                skeleton_sample_limit = 0,
                game_edition = GAME_EDITION,
                runtime_variant = VARIANT,
            }
        end
        package.preload["fd_tcode.core.generic_hanime_probe"] = function()
            return {
                clear_cache = function() end,
                sample = function()
                    if phase == "waiting" then return nil, "missing component" end
                    return {
                        participants = {participant("A\tB\1C", 1), participant("B", 2)},
                        hanime_identity = {hanime_id = "ID-1"},
                    }
                end,
            }
        end
        package.preload["fd_tcode.core.hanime_detector"] = function()
            return {
                clear_cache = function() end,
                sample = function()
                    return {active = phase ~= "inactive", state = phase, identity = {hanime_id = "ID-1"}}
                end,
            }
        end
        package.preload["fd_tcode.core.log"] = function()
            return {info = function() end, warn = function() end, error = function() end}
        end
        '''
    )
    lua.globals().GAME_EDITION = game_edition
    lua.globals().VARIANT = variant
    source = (ROOT / edition / "fd_tcode_probe/Scripts/fd_tcode/core/skeleton_stream.lua").read_text(encoding="utf-8")
    stream = lua.execute(source)
    stream.start()
    lua.globals().sample_callback()
    lua.globals().phase = "waiting"
    lua.globals().sample_callback()
    lua.globals().phase = "inactive"
    lua.globals().sample_callback()
    stream.stop()
    raw_lines = [lua.globals().output_lines[i] for i in range(1, len(lua.globals().output_lines) + 1)]
    records = [json.loads(line) for line in raw_lines]
    types = [record["type"] for record in records]
    states = [record["state"] for record in records if record["type"] == "skeleton_frame_end"]
    assert types[:3] == ["skeleton_binary", "skeleton_binary", "skeleton_frame_end"], types
    assert states == ["active", "waiting", "inactive", "stopped"], states
    active = records[:3]
    assert all(r["sessionId"] == active[0]["sessionId"] for r in records)
    assert [r["frameIndex"] for r in active[:2]] == [0, 1]
    assert all(r["frameSequence"] == active[0]["frameSequence"] for r in active)
    assert active[2]["participantCount"] == 2
    assert active[2]["timestampMs"] == active[0]["timestampMs"]
    assert active[2]["edition"] == game_edition
    assert active[2]["runtimeVariant"] == variant
    assert {bone["name"] for bone in active[0]["bones"]} >= {"Penis01", "Penis02", "Penis09", "M_Hips"}
    assert active[1]["trailer"]["targetFrames"][0]["sourceBone"] == "M_Gen"
    assert active[0]["trailer"]["directGeometry"]["l0MaxMeters"] == 1
    assert active[0]["modelName"] == "A\tB\x01C"
    path = OUTPUT / (edition + ".ndjson")
    path.write_text("\n".join(raw_lines) + "\n", encoding="utf-8")
    lua.globals().phase = "active"
    stream.start()
    lua.globals().fail_write = True
    lua.globals().sample_callback()
    assert stream.spool is None, "nil,error write result must close spool"
    stream.stop()
    stream.start()
    lua.globals().phase = "waiting"
    lua.globals().fail_flush = True
    lua.globals().sample_callback()
    assert stream.spool is None, "nil,error flush result must close spool"
    stream.stop()
    stream.start(lua.table_from({"stop_when_inactive": True}))
    lua.globals().phase = "inactive"
    lua.globals().sample_callback()
    assert stream.running is False
    assert json.loads(lua.globals().output_lines[len(lua.globals().output_lines)])["state"] == "stopped"
    config = lua.eval('package.loaded["fd_tcode.config"]')
    config.skeleton_spool_max_bytes = 1
    config.skeleton_spool_flush_interval_frames = 1
    lua.globals().phase = "active"
    stream.start()
    lua.globals().sample_callback()
    first = [json.loads(lua.globals().output_lines[i]) for i in range(1, len(lua.globals().output_lines) + 1)]
    assert len(first) == 3 and first[-1]["type"] == "skeleton_frame_end"
    first_session = first[0]["sessionId"]
    assert stream.rotation_pending is True
    lua.globals().sample_callback()
    second = [json.loads(lua.globals().output_lines[i]) for i in range(1, len(lua.globals().output_lines) + 1)]
    assert len(second) == 3 and second[-1]["type"] == "skeleton_frame_end"
    assert second[0]["sessionId"] != first_session and second[0]["frameSequence"] == 1
    assert all(row["sessionId"] == second[0]["sessionId"] for row in second)
    lua.globals().open_fail_count = 1 if edition == "fallen-doll-playtest" else 2
    lua.globals().sample_callback()
    assert stream.spool is None, "rotation open failure must close spool"
    lua.globals().sample_callback()  # reopen; this callback does not sample
    lua.globals().sample_callback()
    recovered = [json.loads(lua.globals().output_lines[i]) for i in range(1, len(lua.globals().output_lines) + 1)]
    assert len(recovered) == 3 and recovered[-1]["type"] == "skeleton_frame_end"
    assert recovered[0]["sessionId"] != second[0]["sessionId"]
    assert recovered[0]["frameSequence"] == 1
    assert lua.globals().seek_count >= 2
    before_seek_count = lua.globals().seek_count
    config.skeleton_spool_max_bytes = 0
    lua.globals().sample_callback()
    after_disable = [json.loads(lua.globals().output_lines[i]) for i in range(1, len(lua.globals().output_lines) + 1)]
    assert len(after_disable) == 6
    assert after_disable[3]["sessionId"] == recovered[0]["sessionId"]
    assert after_disable[3]["frameSequence"] == 2
    assert lua.globals().seek_count == before_seek_count
    print(edition, len(records), "records", states, path)
