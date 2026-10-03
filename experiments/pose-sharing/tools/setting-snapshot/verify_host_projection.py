"""Canonical host values only; native memory reads/identity journals are not mocked as verified."""
from pathlib import Path
import copy,hashlib,json,math
import host_setting_projection as H
HERE=Path(__file__).resolve().parent
def make(shape):
    k=shape['kind']
    if k=='StructProperty':return {p['name']:make(p)for p in H.SCHEMAS[shape['struct']]['fields']}
    if k=='ArrayProperty':return []
    if k=='BoolProperty':return False
    if k=='StrProperty':return '颜诗 🐈'
    if k in ['FloatProperty','DoubleProperty']:return 0.5
    if k in ['IntProperty','EnumProperty']:return 0
    if k=='SoftObjectProperty':return 'unsupported'
    raise AssertionError(k)
target=make(dict(kind='StructProperty',struct='F_CharacterSetting'))
target['RoleId']=32
source={p['source']:copy.deepcopy(target[p['target']])for p in H.PLAN['top_source_mapping']}
source['Data']['SocksCustom']={'Keys':[1,9],'Values':[0.25,0.75]}
apparel=make(dict(kind='StructProperty',struct='F_ApparelPartsCustomData'))
apparel.update(ApparelPart=2,FullStateMaterialIndex=3,HalfStateMaterialIndex=4,CustomColorIndex=[0,2],
               CustomColor=[{'R':0.1,'G':0.2,'B':0.3,'A':1.0}],CustomColorRoughness=[0.5,0.75])
source['CurrentSuitColorCustomData']=[apparel]
results=[]
first=H.verify_two_complete_projections(source,copy.deepcopy(source),32,32)
assert len(first)==9 and first['RoleId']==32 and first['Colors'][0]['CustomColorRoughness']==[0.5,0.75]
assert first['CustomData']['DoodleTattoo']==[]
first['CustomData']['SocksCustom']['Keys'][0]=77;first['Colors'][0]['CustomColorIndex'][0]=77
assert source['Data']['SocksCustom']['Keys'][0]==1 and source['CurrentSuitColorCustomData'][0]['CustomColorIndex'][0]==0
results.append(dict(name='all90_schema_fields_nested_detached_unicode_and_empty_arrays',passed=True))
def reject(name,change,second_change=None,role_after=32):
    a=copy.deepcopy(source);b=copy.deepcopy(source);change(a)
    if second_change:second_change(b)
    else:b=copy.deepcopy(a)
    try:H.verify_two_complete_projections(a,b,32,role_after);raise AssertionError(name+' accepted')
    except H.Rejected as e:results.append(dict(name=name,passed=True,error=str(e)))
reject('missing_one_of_eight_sources',lambda a:a.pop('DIYState'))
reject('missing_nested_field',lambda a:a['Data'].pop('SkinColor'))
reject('extra_nested_field',lambda a:a['Data'].__setitem__('Unknown',0))
reject('boolean_not_integer',lambda a:a.__setitem__('ApplyColorToAll',1))
reject('int32_overflow',lambda a:a.__setitem__('CurrentSuitID',2**31))
reject('enum_underlying_overflow',lambda a:a['DataDressState'].__setitem__('UpperState',256))
reject('float32_overflow',lambda a:a['Data']['HairColor'].__setitem__('R',1e99))
reject('nonfinite_double',lambda a:a['Data'].__setitem__('SkinColor',math.nan))
reject('invalid_surrogate',lambda a:a['Data'].__setitem__('Name','\ud800'))
reject('string_bound',lambda a:a['Data'].__setitem__('Name','x'*9000))
reject('per_array_count',lambda a:a['Data']['SocksCustom'].__setitem__('Keys',list(range(257))))
reject('empty_array_must_remain_array',lambda a:a['Data'].__setitem__('DoodleTattoo',{}))
reject('reachable_soft_img_rejected_even_empty_string',lambda a:a['Data'].__setitem__('DoodleTattoo',[{'TattooType':0,'TattooValue':{'Rotation':0.0,'Color':{'R':0.0,'G':0.0,'B':0.0,'A':1.0},'Img':'','IsOpen':False}}]))
reject('deep_value_changes_between_passes',lambda a:None,lambda b:b['Data']['SocksCustom']['Values'].__setitem__(1,0.5))
reject('role_changed_between_passes',lambda a:None,role_after=31)
reject('signed_zero_changed_between_passes',lambda a:a['Data'].__setitem__('SkinColor',0.0),lambda b:b['Data'].__setitem__('SkinColor',-0.0))
# CurrentRole=0 must never overwrite the separately supplied native RoleId=32.
result=H.project_component(source,32);assert result['RoleId']==32
results.append(dict(name='independent_native_role32_not_avatar_current_role0',passed=True))
out=dict(schema='fd-pose-host-projection-offline-verification/v1',offline_only=True,passed=len(results),checks=results,
         game_process_access=False,native_memory_reader_executed=False,actual_complete_snapshot_verified=False,
         engine_owned_setting_verified=False,engine_binding_ticket_open=False,
         source_sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest()for p in [HERE/'host_setting_projection.py',HERE/'host-type-plan.json',Path(__file__)]})
(HERE/'host-projection-verification.json').write_text(json.dumps(out,indent=2),encoding='utf-8')
# Deliberately synthetic checked-reader input for reproducible CLI use.
(HERE/'synthetic-checked-reader-input.json').write_text(json.dumps({'offline_fixture':True,'role_id_before':32,'role_id_after':32,
    'first_source_fields':source,'second_source_fields':copy.deepcopy(source)},ensure_ascii=False,indent=2),encoding='utf-8')
print(f'{len(results)} host canonical projection checks passed; native full snapshot remains unverified')
