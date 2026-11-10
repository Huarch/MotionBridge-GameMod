"""Exercise real edition catalogs and Lua serialization with synthetic poses.

This verifies the declaration/wire path, not UE bone sampling or hardware.
"""
import argparse
import json
import tempfile
from pathlib import Path

from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = Path("fd_tcode_probe/Scripts/fd_tcode")


def run(output: Path):
    output.mkdir(parents=True, exist_ok=True)
    for edition, wire_edition, catalog_id, expected_count, filename in (
        ("fallen-doll-demo", "demo-ue4.25", "alet-humanoid", 3, "demo.ndjson"),
        ("fallen-doll-playtest", "playtest-ue5", "ada-humanoid", 10, "playtest-ada.ndjson"),
        ("fallen-doll-playtest", "playtest-ue5", "alet-humanoid", 10, "playtest-alet.ndjson"),
    ):
        lua = LuaRuntime(unpack_returned_tuples=True)
        catalog = lua.execute((ROOT / edition / SCRIPTS / "data/target_frame_catalog.lua").read_text(encoding="utf-8"))
        assert catalog.edition == wire_edition
        marked = []
        for character, surfaces in catalog.catalogs.items():
            selected = [f for _, f in surfaces.items() if f.contactSemantic == "vaginal_origin"]
            assert len(selected) == 1, (edition, character)
            assert selected[0].originMode == "lateral_midpoint", "Internal pivot must not replace the physical entrance"
            if edition == "fallen-doll-demo" or character in ("alet-humanoid", "anya-humanoid", "erika-humanoid"):
                assert selected[0].leftBone == "L_Labia_Minora3" and selected[0].rightBone == "R_Labia_Minora3"
            gen = "gen" if character == "ada-humanoid" else "M_Gen"
            assert selected[0].orientationBone == gen, "Verified rigid entrance direction was lost"
            assert selected[0].contactInteriorBone == gen
            assert selected[0].orientationUpAxis == "+local_y"
            assert selected[0].orientationRightAxis == ("+local_x" if character == "ada-humanoid" else "-local_x")
            assert selected[0].mode == "plane_intersection"
            assert selected[0].translationMode == "plane_intersection"
            assert selected[0].sourceBone == selected[0].originBone
            assert len({selected[0][k] for k in ("originBone", "forwardBone", "leftBone", "rightBone")}) == 4
            for _, surface in surfaces.items():
                if surface != selected[0] and surface.sourceBone not in ("M_Gen", "gen"):
                    assert surface.contactSemantic != "vaginal_origin", "Other contact types must not opt into vaginal geometry"
            marked.append(character)
        assert len(marked) == expected_count
        surfaces = catalog.catalogs[catalog_id]
        spec = next(dict(f.items()) for _, f in surfaces.items() if f.contactSemantic == "vaginal_origin")
        lua.execute(r'''
            output_lines = {}
            os.time = function() return 1000 end
            os.clock = function() return 1 end
            os.execute = function() return true end
            io.open = function()
                output_lines = {}
                return {
                    write = function(self, line) table.insert(output_lines, line); return self end,
                    flush = function() return true end,
                    close = function() return true end,
                }
            end
            LoopInGameThreadWithDelay = function(interval, callback) sample_callback = callback; return 1 end
            CancelDelayedAction = function() end
            package.preload['fd_tcode.config'] = function()
                return {
                    version='vaginal-contact-test', game_edition=GAME_EDITION, runtime_variant='standard',
                    skeleton_spool_path='mock.ndjson', skeleton_sample_interval_ms=20,
                    skeleton_spool_flush_interval_frames=1, skeleton_log_interval_frames=500,
                    hanime_poll_interval_ms=250, skeleton_sample_limit=0,
                }
            end
            package.preload['fd_tcode.core.generic_hanime_probe'] = function()
                return {clear_cache=function() end, sample=function() return sample_value end}
            end
            package.preload['fd_tcode.core.hanime_detector'] = function()
                return {clear_cache=function() end,
                    sample=function() return {active=true, identity={hanime_id='vaginal-fixture'}} end}
            end
            package.preload['fd_tcode.core.log'] = function()
                return {info=function() end, warn=function() end, error=function() end}
            end
        ''')
        lua.globals().GAME_EDITION = wire_edition

        def bone(pos):
            return {"position": pos, "rotation": [0, 0, 0, 1]}

        reference = {
            "stable_key": "reference", "model_name": "reference", "role": "male", "role_index": 0,
            "catalog_id": "male-b-humanoid", "bone_names": ["Penis01", "Penis02", "Penis09", "M_Hips"],
            "bones": {"Penis01": bone([0, 0, 0]), "Penis02": bone([0, 2.6, 0]),
                      "Penis09": bone([0, 20, 0]), "M_Hips": bone([0, 0, 0])},
        }
        target_bones = {
            spec["originBone"]: bone([0, 10, 0]), spec["forwardBone"]: bone([0, 10, -10]),
            spec["leftBone"]: bone([-6, 10, 0]), spec["rightBone"]: bone([6, 10, 0]),
        }
        target = {
            "stable_key": "target", "model_name": "target", "role": "female", "role_index": 0,
            "catalog_id": catalog_id, "bone_names": list(target_bones), "bones": target_bones,
            "contact_bone_names": [spec["sourceBone"]], "target_frames": [spec],
        }
        lua.globals().sample_value = lua.table_from({"participants": [reference, target],
            "hanime_identity": {"hanime_id": "vaginal-fixture"}}, recursive=True)
        stream = lua.execute((ROOT / edition / SCRIPTS / "core/skeleton_stream.lua").read_text(encoding="utf-8"))
        stream.start()
        lua.globals().sample_callback()
        records = [json.loads(line) for _, line in lua.globals().output_lines.items()]
        assert len(records) == 3 and records[-1]["type"] == "skeleton_frame_end"
        assert records[-1]["edition"] == wire_edition
        assert records[1]["trailer"]["targetFrames"][0]["contactSemantic"] == "vaginal_origin"
        assert records[1]["trailer"]["targetFrames"][0]["sourceBone"] == spec["sourceBone"]
        if spec.get("orientationBone"):
            encoded = records[1]["trailer"]["targetFrames"][0]
            for field in ("originMode", "leftBone", "rightBone", "orientationBone", "orientationUpAxis", "orientationRightAxis"):
                assert encoded[field] == spec[field], "Rigid entrance axes must survive the real serializer"
        assert len(records[0]["bones"]) == 4 and len(records[1]["bones"]) == 4
        (output / filename).write_text("\n".join(json.dumps(r, separators=(",", ":")) for r in records) + "\n", encoding="utf-8")
        print(edition, expected_count, "explicit vaginal catalog entries; actual serializer preserved", spec["sourceBone"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", type=Path)
    args = parser.parse_args()
    run(args.output_dir or Path(tempfile.mkdtemp(prefix="vaginal-contract-")))
