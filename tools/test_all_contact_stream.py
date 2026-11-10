"""Run both real edition contracts, samplers and serializers with live-pose mocks.

This verifies the wire pipeline, not Unreal reflection or physical-device motion.
"""
import argparse
import json
import tempfile
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
SUB = Path("fd_tcode_probe/Scripts")


def run(output):
    output.mkdir(parents=True, exist_ok=True)
    for folder, edition, target_id in (("fallen-doll-demo", "demo-ue4.25", "alet-humanoid"),
                                       ("fallen-doll-playtest", "playtest-ue5", "juzi-humanoid")):
        lua = LuaRuntime(unpack_returned_tuples=True)
        scripts = ROOT / folder / SUB
        lua.globals().scripts_path = scripts.as_posix()
        lua.globals().edition = edition
        phases = ['preparation', 'normal', 'ending'] if edition == 'demo-ue4.25' else ['preparation', 'normal', 'special']
        lua.globals().test_phases = lua.table_from(phases)
        lua.globals().transition_phase = phases[-1]
        lua.execute(r'''
            package.path = scripts_path .. '/?.lua;' .. package.path
            lines = {}; tick = 0; calls = 0
            os.time = function() return 1000 end
            os.clock = function() return tick * .02 end
            os.execute = function() return true end
            io.open = function() return {
                write=function(self,line) lines[#lines+1]=line; return self end,
                flush=function() return true end, close=function() end,
                seek=function() return 0 end} end
            LoopInGameThreadWithDelay=function(_,callback) step=callback;return 1 end
            CancelDelayedAction=function() end
            package.preload['fd_tcode.config']=function() return {
                game_edition=edition, version='all-contact-test',all_contact_sampling_enabled=true,
                skeleton_spool_path='mock.ndjson',skeleton_sample_interval_ms=20,skeleton_sample_limit=0,
                skeleton_log_interval_frames=500,hanime_poll_interval_ms=20,
                skeleton_spool_flush_interval_frames=1,hanime_confirm_frames=1} end
            -- All-contact mode must not even load legacy action tables.
            legacy_load_attempts=0
            for _,name in ipairs({'nonhuman_direct_output_profile_data',
                'demo_nonhuman_calibration_data','sylph_direct_l0_profile_data',
                'female_female_direct_l0_profile_data'}) do
                package.preload['fd_tcode.data.'..name]=function()
                    legacy_load_attempts=legacy_load_attempts+1
                    error('legacy action table loaded in all-contact mode: '..name)
                end
            end
            package.preload['fd_tcode.core.log']=function() return {info=function() end,warn=function() end,error=function() end} end
            package.preload['fd_tcode.core.safe']=function() return {
                is_object=function(v) return v~=nil end,object_name=function(v) return v.name end,
                transform_values=function(v) return v end,is_valid_transform=function(v) return v~=nil end} end
            FName=function(v) return v end
            StaticFindObject=function() return function(component,name,space) return component:GetSocketTransform(name,space) end end
            function bone(x,y,z) return {position={x,y,z},rotation={0,0,0,1}} end
            function component(name,values) return {name=name,values=values,
                IsRegistered=function() return true end,
                GetSocketTransform=function(self,name) calls=calls+1;return self.values[name] end} end
        ''')
        contract = lua.eval("require('fd_tcode.core.hanime_motion_contract')")
        if isinstance(contract, tuple): contract = contract[0]
        catalog = lua.eval("require('fd_tcode.data.target_frame_catalog')")
        if isinstance(catalog, tuple): catalog = catalog[0]
        rigs = lua.eval("require('fd_tcode.core.skeleton_catalog')")
        if isinstance(rigs, tuple): rigs = rigs[0]
        female_rigs = 0
        nonhuman_rigs, appendages = 0, 0
        for _, entry in rigs.entries.items():
            result = contract.resolve(entry, lua.table_from({"hanime_id": "unlisted-preparation-or-special"}))
            result = result[0] if isinstance(result, tuple) else result
            assert result is not None, (edition, entry.id)
            assert len(result.target_frames) or len(result.reference_frames), (edition, entry.id)
            if entry.nonhuman_direct:
                nonhuman_rigs += 1
                appendages += len(result.reference_frames)
                assert len(result.reference_frames) >= 1
                if entry.monster_directory == 'Hound':
                    origins = {'Tail0_M', 'Tongue1', 'KnotBnA'}
                    shaft = next(f for _, f in result.reference_frames.items()
                                 if f.referenceOriginBone == 'KnotBnA')
                    assert shaft.referenceDirectionBone == shaft.referenceTipBone == 'knotBn10'
                    assert {'KnotBnA', 'knotBn10'} <= set(result.bone_names.values())
                    assert {f.referenceOriginBone for _, f in result.reference_frames.items()} == origins
                if entry.monster_directory == 'Lloigor':
                    assert {f.referenceOriginBone for _, f in result.reference_frames.items()} == {'j01_joint1', 'j02_joint1'}
                if edition == 'playtest-ue5' and entry.monster_directory == 'Skorpios':
                    assert result.reference_frames[1].referenceDirectionBone == 'Tail002_M'
                if edition == 'playtest-ue5' and entry.monster_directory == 'Shantak':
                    assert result.reference_frames[1].referenceDirectionBone == 'JJ2splineIkBn1'
                if entry.monster_directory == 'Sylph':
                    assert list(result.reference_frames[1].outputAxes.values()) == ['L0']
                    assert result.reference_frames[1].axisFallback.lengthCm == 8.005407333
            if entry.motion_role == "female":
                female_rigs += 1
                assert len(result.target_frames) == 9, (edition, entry.id, "missing target surface")
        assert female_rigs > 0
        assert (nonhuman_rigs, appendages) == ((10, 16) if edition == 'demo-ue4.25' else (18, 24))
        lua.execute("""
            assert(legacy_load_attempts==0, 'legacy action table load attempted')
            for _,name in ipairs({'nonhuman_direct_output_profile_data',
                'demo_nonhuman_calibration_data','sylph_direct_l0_profile_data',
                'female_female_direct_l0_profile_data'}) do
                assert(package.loaded['fd_tcode.data.'..name]==nil, name)
            end
        """)
        print(folder, sum(1 for _ in rigs.entries.items()), "rig contracts resolve;", female_rigs, "female rigs each declare all 9 surfaces")
        for catalog_id, frames in catalog.catalogs.items():
            entry = lua.table_from({"id": catalog_id, "motion_role": "female", "role": "female"})
            result = contract.resolve(entry, lua.table_from({"hanime_id": "unlisted-special", "category": "hand"}))
            result = result[0] if isinstance(result, tuple) else result
            assert len(result.target_frames) == 9, (edition, catalog_id)
            assert len(set(result.bone_names.values())) == len(result.bone_names)
            assert {f.contactSemantic for _, f in result.target_frames.items()} == {
                "vaginal_origin", "anal_origin", "mouth_origin", "left_hand", "right_hand", "left_foot", "right_foot",
                "left_breast_contact", "right_breast_contact"}
        target_entry = {"id": target_id, "role": "female", "motion_role": "female"}
        if edition == 'demo-ue4.25':
            # A rig ID denotes stable facts; synthetic variants need a new ID.
            fallback=lua.table_from({'id':'position-only-fixture','role':'anya','motion_role':'female',
                                    'functional':{'right_hand':'R_Hand','left_foot':'L_Foot'}},recursive=True)
            result=contract.resolve(fallback,lua.table_from({'hanime_id':'unlisted-ending'}))
            result=result[0] if isinstance(result,tuple) else result
            assert len(result.target_frames)==2 and all(f.mode=='point' for _,f in result.target_frames.items())
        reference_entry = {"id": "male-b-humanoid", "role": "male", "motion_role": "male", "functional": {
            "primary_origin": "Penis01", "primary_tip": "Penis02", "extended_tip": "Penis09", "support": "M_Hips"}}
        male_contract = contract.resolve(lua.table_from(reference_entry, recursive=True), lua.table_from({"hanime_id":"unlisted"}))
        male_contract = male_contract[0] if isinstance(male_contract, tuple) else male_contract
        assert male_contract.reference_frames[1].referenceDirectionBone == "Penis09"
        assert male_contract.reference_frames[1].referenceTipBone == "Penis09"
        lua.globals().target_entry = lua.table_from(target_entry, recursive=True)
        lua.globals().reference_entry = lua.table_from(reference_entry, recursive=True)
        lua.execute(r'''
            local Contract=require('fd_tcode.core.hanime_motion_contract')
            target_contract=Contract.resolve(target_entry,{hanime_id='unlisted',category='hand'})
            target_values={}
            for _,name in ipairs(target_contract.bone_names) do target_values[name]=bone(100,10,5) end
            for i,spec in ipairs(target_contract.target_frames) do
                local x = spec.contactSemantic=='right_foot' and 0 or 100+i*10
                target_values[spec.sourceBone]=bone(x,10,0)
                target_values[spec.originBone]=bone(x,10,0)
                if spec.forwardBone then target_values[spec.forwardBone]=bone(x,10,3) end
                if spec.leftBone then target_values[spec.leftBone]=bone(x-3,10,0) end
                if spec.rightBone then target_values[spec.rightBone]=bone(x+3,10,0) end
            end
            reference_values={Penis01=bone(0,0,0),Penis02=bone(0,5,0),Penis09=bone(0,20,0),
                M_Hips=bone(0,0,0),M_Spine1=bone(0,0,20),L_Thigh=bone(-10,0,0),R_Thigh=bone(10,0,0)}
            reference_component=component('reference-actor',reference_values)
            target_component=component('target-actor',target_values)
            identity={hanime_id='unlisted-preparation',category='hand',phase='preparation',experiment_requested_state=1,experiment_playing_state=2,participant_bindings={
                {component=reference_component,catalog_entry=reference_entry,component_name='reference-actor'},
                {component=target_component,catalog_entry=target_entry,component_name='target-actor'}}}
            package.preload['fd_tcode.core.hanime_detector']=function() return {
                clear_cache=function() end,sample=function() return {active=true,state='active',identity=identity} end} end
            probe=require('fd_tcode.core.generic_hanime_probe')
            -- Move each declared nonhuman origin after sampling. A new action
            -- name/phase must still read the new live pose from the same rig.
            local saved_identity=identity
            for _,entry in pairs(require('fd_tcode.core.skeleton_catalog').entries) do
                if entry.nonhuman_direct then
                    local rig_contract=Contract.resolve(entry,{hanime_id='unknown-setup',category='hand'})
                    local values={}
                    for _,name in ipairs(rig_contract.bone_names) do values[name]=bone(10,20,30) end
                    local body=component(entry.id,values)
                    identity={hanime_id='unknown-setup',phase='preparation',participant_bindings={
                        {component=body,catalog_entry=entry,component_name=entry.id},
                        {component=target_component,catalog_entry=target_entry,component_name='target-actor'}}}
                    local before=assert(probe.sample({active=true,identity=identity}))
                    local origin=rig_contract.reference_frames[1].referenceOriginBone
                    values[origin]=bone(123,234,345)
                    identity.hanime_id='unknown-other-action';identity.phase=transition_phase
                    identity.category='mouth'
                    local after=assert(probe.sample({active=true,identity=identity}))
                    local first,second
                    for _,p in ipairs(before.participants) do if p.catalog==entry.id then first=p end end
                    for _,p in ipairs(after.participants) do if p.catalog==entry.id then second=p end end
                    assert(first and second and first.stable_key==second.stable_key,entry.id)
                    assert(first.bones[origin].position[1]==10 and second.bones[origin].position[1]==123,entry.id)
                    assert(second.bones[origin].position[2]==234 and second.bones[origin].position[3]==345,entry.id)
                end
            end
            identity=saved_identity
            local sample=assert(probe.sample({active=true,identity=identity}))
            assert(#sample.participants==2)
            first_key=sample.participants[1].stable_key
            identity.hanime_id='unlisted-'..transition_phase;identity.phase=transition_phase
            sample=assert(probe.sample({active=true,identity=identity}))
            assert(sample.participants[1].stable_key==first_key)
            -- An optional missing surface must not suppress other fresh positions.
            local omitted=target_contract.target_frames[1].sourceBone
            local saved=target_values[omitted];target_values[omitted]=nil
            assert(probe.sample({active=true,identity=identity}))
            target_values[omitted]=saved
            -- A failed third participant cannot be dropped just because
            -- the surviving two still form a reference/target pair.
            identity.participant_bindings[3]={component=component('extra',{}),
                component_name='extra',catalog_entry=target_entry,participant_priority=2}
            local partial,partial_reason=probe.sample({active=true,identity=identity})
            assert(partial==nil and partial_reason:find('incomplete',1,true),partial_reason)
            identity.participant_bindings[3]=nil
            assert(probe.sample({active=true,identity=identity}))
            stream=require('fd_tcode.core.skeleton_stream');stream.start()
            for _,phase in ipairs(test_phases) do
                identity.phase=phase;tick=tick+1;step()
            end
        ''')
        records = [json.loads(v) for _, v in lua.globals().lines.items()]
        participants = [r for r in records if r["type"] == "skeleton_binary"]
        assert participants and all(r["trailer"]["contactSelection"] == "all" for r in participants)
        assert all("referenceFrames" in r["trailer"] for r in participants)
        targets = [r for r in participants if len(r["trailer"]["targetFrames"]) == 9]
        assert targets and all(len(r["trailer"]["contactBones"]) == 9 for r in targets)
        for record in targets:
            trailer=record['trailer']
            interior=next(s for s in trailer['targetFrames'] if s['contactSemantic']=='vaginal_origin')['contactInteriorBone']
            assert interior == ('gen' if trailer['catalogId']=='ada-humanoid' else 'M_Gen')
        if edition=='playtest-ue5':
            assert catalog.catalogs['ada-humanoid'][1].contactInteriorBone=='gen'
            assert catalog.catalogs['alet-humanoid'][1].contactInteriorBone=='M_Gen'
        if edition == 'demo-ue4.25':
            assert all(r["trailer"]["experimentRequestedState"] == 1 and r["trailer"]["experimentPlayingState"] == 2 for r in participants)
        assert all(any(r["trailer"]["hanimePhase"] == phase for r in targets) for phase in phases)
        lua.execute('stream.stop()')
        stopped=json.loads(lua.globals().lines[len(lua.globals().lines)])
        assert stopped['type']=='skeleton_frame_end' and stopped['participantCount']==0 and stopped['contactSelection']=='all'
        (output / f"{folder}.ndjson").write_text("\n".join(json.dumps(r, separators=(",", ":")) for r in records)+"\n",encoding="utf-8")
        print(folder, len(participants), "participant packets, all 9 surfaces in " + '/'.join(phases) + "; identity stable")

    # The real Playtest lifecycle gate must remain separate from actor discovery.
    lua=LuaRuntime(unpack_returned_tuples=True)
    lua.globals().scripts_path=(ROOT/'fallen-doll-playtest'/SUB).as_posix()
    lua.execute(r'''
        package.path=scripts_path..'/?.lua;'..package.path
        package.preload['fd_tcode.core.log']=function() return {info=function() end,warn=function() end} end
        RegisterHook=function(path,callback) hook=callback;return 1,2 end
        gate=require('fd_tcode.core.local_player_action_gate')
        observed=false;gate.start(function(active) observed=active end)
        assert(not gate.is_active() and not observed)
        local function param(value) return {get=function() return value end} end
        hook(nil,param(999),param(999),param(2))
        assert(gate.is_active() and observed)
        hook(nil,param(2),param(2),param(0))
        assert(not gate.is_active() and not observed)
        hook(nil,param(0),param(0),param(4))
        assert(gate.is_active())
        gate.world_changed()
        assert(not gate.is_active() and not observed)
    ''')
    print('Playtest local gate: inactive by default, validated enum slot, enter/exit/world reset passed')


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--output-dir",type=Path,default=Path(tempfile.mkdtemp(prefix="all-contact-stream-")))
    run(parser.parse_args().output_dir)
