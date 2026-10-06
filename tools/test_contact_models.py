"""Verify actual edition contact contracts and serializers using mock poses.

No UE process or device is involved. Fixtures test the native wire path only.
"""
import argparse
import json
import tempfile
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
SUB = Path("fd_tcode_probe/Scripts/fd_tcode")
KINDS = {"mouth": "mouth_origin", "anal": "anal_origin", "hand": "right_hand",
         "foot": "right_foot", "breast": "right_breast_contact"}
MOCK = r'''
output_lines={}
os.time=function() return 1000 end
os.clock=function() return 1 end
os.execute=function() return true end
io.open=function()
    output_lines={}
    return {write=function(self,line) table.insert(output_lines,line); return self end,
        flush=function() return true end,close=function() return true end}
end
LoopInGameThreadWithDelay=function(interval,callback) sample_callback=callback; return 1 end
CancelDelayedAction=function() end
package.preload['fd_tcode.config']=function()
    return {version='contact-model-test',game_edition=GAME_EDITION,runtime_variant='standard',
        skeleton_spool_path='mock.ndjson',skeleton_sample_interval_ms=20,
        skeleton_spool_flush_interval_frames=1,skeleton_log_interval_frames=500,
        hanime_poll_interval_ms=250,skeleton_sample_limit=0}
end
package.preload['fd_tcode.data.target_frame_catalog']=function() return target_catalog end
package.preload['fd_tcode.core.generic_hanime_probe']=function()
    return {clear_cache=function() end,sample=function() return sample_value end}
end
package.preload['fd_tcode.core.hanime_detector']=function()
    return {clear_cache=function() end,sample=function() return {active=true,identity={hanime_id='fixture'}} end}
end
package.preload['fd_tcode.core.log']=function()
    return {info=function() end,warn=function() end,error=function() end}
end
'''


def bone(position, rotation=None):
    return {"position": position, "rotation": rotation or [0, 0, 0, 1]}


def positions(spec):
    origin = [0, 10, 0]
    points = {spec["originBone"]: bone(origin)}
    semantic = spec["contactSemantic"]
    if "breast" in semantic:
        points[spec["leftBone"]] = bone([-6, 10, -3])
        points[spec["rightBone"]] = bone([6, 10, -3])
        # Forward is the selected breast base and is already one lateral bone.
        x = 6 if semantic.startswith("right") else -6
        points[spec["originBone"]] = bone([x, 10, 0])
    elif semantic.endswith("hand") or semantic.endswith("foot"):
        points[spec["forwardBone"]] = bone([0, 18, 0])
        points[spec["leftBone"]] = bone([0, 10, -4])
        points[spec["rightBone"]] = bone([0, 10, 4])
    elif spec.get("orientationOriginBone"):
        points[spec["forwardBone"]] = bone([0, 10, -8])
        points[spec["orientationOriginBone"]] = bone([0, 3, 0])
        points[spec["leftBone"]] = bone([-2, 10, 0])
        points[spec["rightBone"]] = bone([2, 10, 0])
        points[spec["orientationLeftBone"]] = bone([-2, 9, 0])
        points[spec["orientationRightBone"]] = bone([2, 9, 0])
    else:
        points[spec["forwardBone"]] = bone([0, 10, -8])
        points[spec["leftBone"]] = bone([-4, 10, 0])
        points[spec["rightBone"]] = bone([4, 10, 0])
    if spec.get("orientationBone"):
        points[spec["orientationBone"]] = bone(origin, [-.5, .5, .5, .5])
    return points


def check_partial_sampling(lua, edition, contract, entry, identity, frames, target_bones):
    """Use the real sampler with failing UE reads, then its actual serializer."""
    lua.globals().native_contract = contract
    lua.execute(r'''
        package.loaded['fd_tcode.core.hanime_motion_contract'] = native_contract
        package.preload['fd_tcode.core.safe'] = function()
            return {is_object=function(v) return v ~= nil end,
                object_name=function(v) return v.name end,
                transform_values=function(v) return v end,
                is_valid_transform=function(v) return v ~= nil end}
        end
        package.preload['fd_tcode.core.skeleton_catalog'] = function() return {} end
        FName=function(name) return name end
        StaticFindObject=function()
            return function(component, name, space) return component:GetSocketTransform(name, space) end
        end
        function mock_component(name, values)
            return {name=name, values=values, IsRegistered=function() return true end,
                GetSocketTransform=function(self, bone_name)
                    assert(self.values[bone_name], 'unreadable mock bone: ' .. bone_name)
                    return self.values[bone_name]
                end}
        end
    ''')
    probe = lua.execute((ROOT / edition / SUB / "core/generic_hanime_probe.lua").read_text(encoding="utf-8"))
    reference_bones = {"Penis01": bone([0, 0, 0]), "Penis02": bone([0, 2.6, 0]),
        "Penis09": bone([0, 20, 0]), "M_Hips": bone([0, 0, 0]),
        "M_Spine1": bone([0, 0, 12]), "L_Thigh": bone([-8, 0, 0]), "R_Thigh": bone([8, 0, 0])}
    reference_entry = lua.table_from({"id": "male-b-humanoid", "role": "male", "motion_role": "male",
        "functional": {"primary_origin": "Penis01", "primary_tip": "Penis02", "extended_tip": "Penis09", "support": "M_Hips"}}, recursive=True)
    reference_component = lua.globals().mock_component("reference", lua.table_from(reference_bones, recursive=True))
    target_component = lua.globals().mock_component("target", lua.table_from(target_bones, recursive=True))
    identity.participant_bindings = lua.table_from([
        {"component": reference_component, "catalog_entry": reference_entry},
        {"component": target_component, "catalog_entry": entry}], recursive=True)
    hanime = lua.table_from({"active": True, "identity": identity}, recursive=True)

    def sample():
        result = probe.sample(hanime)
        return result[0] if isinstance(result, tuple) else result

    assert sample() is not None, "Complete real sampler input must succeed"
    missing = {frames[0].get("orientationOriginBone") or frames[0]["forwardBone"]}
    for other in frames[1:]:
        missing.update(other[field] for field in ("sourceBone", "originBone", "forwardBone", "leftBone", "rightBone"))
    available = {name: pose for name, pose in target_bones.items() if name not in missing}
    target_component["values"] = lua.table_from(available, recursive=True)
    partial = sample()
    assert partial is not None and len(partial.participants) == 2, "Direction/other-side failure must retain the pair"
    target = next(p for _, p in partial.participants.items() if p.motion_contract_kind == "target")
    assert set(target.bone_names.values()) == set(available), "Only successfully read bones may be emitted"
    assert len(target.target_frames) == len(frames), "Partial reads must retain the declared contact models"
    lua.globals().sample_value = partial
    previous = len(lua.globals().output_lines)
    lua.globals().sample_callback()
    records = [json.loads(lua.globals().output_lines[i]) for i in range(previous + 1, len(lua.globals().output_lines) + 1)]
    assert len(records) == 3 and records[-1]["state"] == "active"
    encoded = next(r for r in records[:-1] if r["trailer"]["targetFrames"])
    assert {b["name"] for b in encoded["bones"]} == set(available)

    # Recovery must use the full cached contract, not the filtered output list.
    target_component["values"] = lua.table_from(target_bones, recursive=True)
    restored = sample()
    target = next(p for _, p in restored.participants.items() if p.motion_contract_kind == "target")
    assert set(target.bone_names.values()) == set(target_bones)
    positions_missing = {f[field] for f in frames for field in ("sourceBone", "originBone")}
    target_component["values"] = lua.table_from({n: p for n, p in target_bones.items() if n not in positions_missing}, recursive=True)
    assert sample() is None, "Missing every contact position must still reject the pair"
    target_component["values"] = lua.table_from(target_bones, recursive=True)
    reference_component["values"]["Penis02"] = None
    assert sample() is None, "A missing required reference bone must still reject the pair"


def run(output):
    output.mkdir(parents=True, exist_ok=True)
    for edition, wire, prefix in (("fallen-doll-demo", "demo-ue4.25", "demo"),
                                 ("fallen-doll-playtest", "playtest-ue5", "playtest")):
        counts = {}
        for kind, wanted in KINDS.items():
            lua = LuaRuntime(unpack_returned_tuples=True)
            lua.globals().GAME_EDITION = wire
            catalog = lua.execute((ROOT / edition / SUB / "data/target_frame_catalog.lua").read_text(encoding="utf-8"))
            assert catalog.edition == wire
            for actor, frames in catalog.catalogs.items():
                semantics = [f.contactSemantic for _, f in frames.items()]
                assert len(semantics) == 9 and len(set(semantics)) == 9
                assert wanted in semantics, (edition, actor, kind)
            counts[kind] = sum(1 for _ in catalog.catalogs.items())
            assert counts[kind] == (2 if prefix == "demo" else 10)
            lua.globals().target_catalog = catalog
            lua.execute(MOCK)
            # Functional identity comes from the actual native contact catalog.
            functional = {f.contactSemantic: f.sourceBone for _, f in catalog.catalogs["alet-humanoid"].items()}
            entry = lua.table_from({"id": "alet-humanoid", "role": "alet", "motion_role": "female", "functional": functional}, recursive=True)
            identity = lua.table_from({"hanime_id": "AletMale_Hand02" if kind == "hand" else "fixture-" + kind, "category": kind})
            contract = lua.execute((ROOT / edition / SUB / "core/hanime_motion_contract.lua").read_text(encoding="utf-8"))
            resolved = contract.resolve(entry, identity)
            resolved = resolved[0] if isinstance(resolved, tuple) else resolved
            frames = [dict(f.items()) for _, f in resolved.target_frames.items()]
            specs = {f["contactSemantic"]: f for f in frames}
            assert wanted in specs
            if kind in ("hand", "foot", "breast"):
                assert len(specs) == 2, "Both declared side candidates must survive the contract"
            selected = specs[wanted]
            if kind == "hand":
                assert selected["orientationBone"] == "R_Hand"
                assert selected["orientationUpAxis"] == "+local_z" and selected["orientationRightAxis"] == "-local_y"
                assert selected["l0MinMeters"] == .08 and selected["l0MaxMeters"] == .27
                assert specs["left_hand"].get("orientationBone") is None
                # Exact action override must not mutate the global template.
                assert next(f for _, f in catalog.catalogs["alet-humanoid"].items() if f.contactSemantic == "right_hand").orientationBone is None
            target_bones = {}
            for spec in frames:
                target_bones.update(positions(spec))
            assert set(resolved.bone_names.values()) <= set(target_bones), "Every requested direction bone must be available in the fixture"
            reference = {"stable_key": "reference", "model_name": "reference", "role": "male", "role_index": 0,
                "bone_names": ["Penis01", "Penis02", "Penis09", "M_Hips"],
                "bones": {"Penis01": bone([0, 0, 0]), "Penis02": bone([0, 2.6, 0]), "Penis09": bone([0, 20, 0]), "M_Hips": bone([0, 0, 0])}}
            target = {"stable_key": "target", "model_name": "target", "role": "female", "role_index": 0,
                "catalog_id": "alet-humanoid", "bone_names": list(target_bones), "bones": target_bones,
                "contact_bone_names": list(resolved.preferred_bone_names.values()), "target_frames": frames}
            # Foot/breast have no separate preferred list in the old contract;
            # retain the catalog's explicit order for the consumer's selection.
            if not target["contact_bone_names"]:
                target["contact_bone_names"] = [f["sourceBone"] for f in frames]
            lua.globals().sample_value = lua.table_from({"participants": [reference, target],
                "hanime_identity": {"hanime_id": "AletMale_Hand02" if kind == "hand" else "fixture-" + kind}}, recursive=True)
            stream = lua.execute((ROOT / edition / SUB / "core/skeleton_stream.lua").read_text(encoding="utf-8"))
            stream.start()
            lua.globals().sample_callback()
            records = [json.loads(lua.globals().output_lines[i]) for i in range(1, len(lua.globals().output_lines)+1)]
            assert len(records) == 3 and records[-1]["edition"] == wire
            encoded = records[1]["trailer"]["targetFrames"]
            assert encoded[0]["contactSemantic"] == wanted
            if kind == "hand":
                assert encoded[0]["l0MinMeters"] == .08 and encoded[0]["orientationBone"] == "R_Hand"
            if kind == "mouth":
                assert encoded[0]["orientationOriginBone"] == "M_Head"
            (output / f"{prefix}-{kind}.ndjson").write_text("\n".join(json.dumps(r, separators=(",", ":")) for r in records)+"\n", encoding="utf-8")
            if kind in ("mouth", "foot"):
                check_partial_sampling(lua, edition, contract, entry, identity, frames, target_bones)
        print(edition, "declarations per body part", counts, "native contract/serializer checks passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output-dir", type=Path)
    args = parser.parse_args()
    run(args.output_dir or Path(tempfile.mkdtemp(prefix="contact-models-")))
