"""Entirely synthetic archive inputs. No recorded actors or game values."""
from pathlib import Path
import copy,sys
sys.path.insert(0,str(Path(__file__).resolve().parent/'setting-snapshot'))
import host_setting_projection as H

def setting_archive_fixture():
    def make(shape):
        kind=shape['kind']
        if kind=='StructProperty':return {p['name']:make(p) for p in H.SCHEMAS[shape['struct']]['fields']}
        if kind=='ArrayProperty':return []
        if kind=='BoolProperty':return False
        if kind=='StrProperty':return 'synthetic test value'
        if kind in ('DoubleProperty','FloatProperty'):return 0.5
        if kind in ('IntProperty','EnumProperty'):return 0
        raise AssertionError('Unsupported reachable synthetic fixture type '+kind)
    def identity(pointer,index,serial):return dict(valid=True,pointer=pointer,index=index,serial=serial)
    logical={name:identity(hex(0x1000+i*0x100),40+i,5+i) for i,name in enumerate(('controller','world','pawn','component'))}
    records={}
    for i,(name,value) in enumerate(logical.items()):
        records[name]=dict(**value,class_identity=identity(hex(0x3000+i*0x100),100+i,0),
            class_name='Fixture '+name,identity_stable=True,outer_chain_matches_anchor_world=name!='world',
            outer_identity=copy.deepcopy(logical['pawn'] if name=='component' else logical['world']))
    target=make(dict(kind='StructProperty',struct='F_CharacterSetting'));target['RoleId']=32
    native=dict(schema='fd-pose-setting-value-snapshot/v1',nonce='synthetic-1',pid=123,created_decimal='456',thread=7,
        trace_epoch=1,last_native_sequence=5,status='ready',error='',role_id=32,read_only=True,
        host_value_snapshot_complete=True,complete_character_setting=False,engine_lifecycle_abi_verified=False,
        engine_binding_ticket_open=False,engine_setting_constructed=False,setting_applied=False,
        runtime_replacement_verified=False,full_projection_reads=2,raw_spans_unchanged=True,
        identities_before=copy.deepcopy(records),identities_after=copy.deepcopy(records),values=target)
    appearance=dict(nonce='synthetic-1',pid=123,process_created='456',thread=7,role_id=32,
        world=copy.deepcopy(logical['world']),context=copy.deepcopy(logical['controller']))
    metadata=dict(setting_values={})
    correlation=dict(getter_snapshot_ready=True,trace_sample_metadata=dict(session=1,anchor_world=copy.deepcopy(logical['world'])))
    return appearance,metadata,correlation,native
