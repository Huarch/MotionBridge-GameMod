"""Check real contracts against curated native skeleton source witnesses.

This checks used-bone availability and reference-pose anatomy. It does not
establish current Unreal binding, animation contact, VR, or device behavior.
"""
import json
import math
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).parent / 'tests/fixtures/rig_reference_evidence.json'
evidence = json.loads(FIXTURE.read_text(encoding='utf-8'))
assert evidence['schema'] == 'fd-rig-reference-evidence/v1'
female_count = 0
female_rigs = set()
assert len(evidence['demoSceneItems']['blueprintDefaults']) == 5
assert all(row['ItemCharacter'] is True for row in evidence['demoSceneItems']['blueprintDefaults'])
for folder, edition in [('fallen-doll-demo', 'demo-ue4.25'), ('fallen-doll-playtest', 'playtest-ue5')]:
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().scripts = (ROOT / folder / 'fd_tcode_probe/Scripts').as_posix()
    lua.globals().edition = edition
    lua.execute("package.path=scripts..'/?.lua;'..package.path;package.preload['fd_tcode.config']=function() return {game_edition=edition,all_contact_sampling_enabled=true} end")

    def load(name):
        result = lua.eval('require')(name)
        return result[0] if isinstance(result, tuple) else result

    catalog = load('fd_tcode.core.skeleton_catalog')
    contracts = load('fd_tcode.core.all_contact_contract')
    cases = [c for c in evidence['cases'] if c['edition'] == edition]
    covered = {c['catalogId'] for c in cases}
    nonhumans = {entry.id for _, entry in catalog.entries.items() if entry.nonhuman_direct}
    assert nonhumans <= covered, (edition, nonhumans - covered)
    if edition == 'playtest-ue5':
        bindings = load('fd_tcode.data.nonhuman_component_binding_data')[edition]
        for _, entry in catalog.entries.items():
            if not entry.nonhuman_direct:
                continue
            facts = evidence['playtestNativeActors'][entry.monster_directory]
            declared = bindings[entry.monster_directory]
            assert declared.ownerClass == facts['ownerClass']
            assert set(declared.componentNames.values()) <= set(facts['objectPropertyNames'])
            for _, name in declared.animBlueprintClasses.items():
                assert any(Path(asset).stem + '_C' == name for asset in facts['animBlueprintAssets'])
    for case in cases:
        contract = contracts.resolve(catalog.by_id[case['catalogId']])
        contract = contract[0] if isinstance(contract, tuple) else contract
        required = set(contract.bone_names.values())
        assert required <= set(case['sourceBoneSubset']), (case['catalogId'], required - set(case['sourceBoneSubset']))
        for _, surface in contract.target_frames.items():
            if surface.contactSemantic in ('right_foot','left_foot') and surface.mode != 'point':
                assert surface.mode == 'foot_surface', (case['catalogId'], surface.contactSemantic)
        region = evidence.get('appendageRegionEvidence', {}).get(case['catalogId'], {})
        if region.get('appendages'):
            expected = {(r['originBone'], r['terminalBone']) for r in region['appendages']}
            actual = {(r.referenceOriginBone, r.referenceTipBone) for _, r in contract.reference_frames.items()}
            assert actual == expected, (case['catalogId'], actual, expected)
            assert all(r['terminalWeightedVertices'] > 0 for r in region['appendages'])
            if edition == 'demo-ue4.25':
                assert all(r['originIsAncestor'] for r in region['appendages'])
        for _, reference in contract.reference_frames.items():
            axis = next(a for a in case['referenceAxes'] if a['originBone'] == reference.referenceOriginBone
                        and a['directionBone'] == reference.referenceDirectionBone
                        and a['tipBone'] == reference.referenceTipBone)
            assert axis['directionLengthCm'] > 0 and axis['spanCm'] > 0, (case['catalogId'], axis)
            if case['catalogId'] == 'nonhuman-playtest-ue5-yeyan':
                region = evidence['appendageRegionEvidence'][case['catalogId']]
                assert reference.referenceOriginBone in region['capWeightedBones']
                assert reference.referenceDirectionBone == reference.referenceTipBone == region['terminalBone']
                assert region['terminalStrongVertices'] > 0
        points = case.get('nativeGenLocalRimCm')
        if not points:
            continue
        female_count += 1
        female_rigs.add((edition, case['catalogId']))
        surface = next(frame for _, frame in contract.target_frames.items() if frame.contactSemantic == 'vaginal_origin')
        assert surface.originMode == 'lateral_midpoint'
        assert surface.orientationBone == surface.contactInteriorBone == case['genBone']
        left, right = points[surface.leftBone], points[surface.rightBone]
        centre = [(a + b) * .5 for a, b in zip(left, right)]
        lateral = [b - a for a, b in zip(left, right)]
        assert surface.orientationUpAxis == '+local_y'
        assert centre[1] / math.sqrt(sum(v*v for v in centre)) > .85, case['catalogId']
        sign = 1 if surface.orientationRightAxis == '+local_x' else -1
        assert lateral[0] * sign / math.sqrt(sum(v*v for v in lateral)) > .98, case['catalogId']
        # The chosen transverse pair must lie near the middle of the actual
        # longitudinal rim, not at either end or an internal pivot.
        zs = [point[2] for point in points.values()]
        assert abs(centre[2] - (min(zs) + max(zs)) * .5) < .5, case['catalogId']
    print(edition, len(cases), 'native mesh witnesses; all', len(nonhumans), 'nonhuman declarations covered')
assert len(female_rigs) == 13 and female_count == 16
print('Native entrance geometry passed:', len(female_rigs), 'female rigs in', female_count,
      'Desktop/VR source witnesses; Talon reverse numbering and ADA lateral sign covered')
