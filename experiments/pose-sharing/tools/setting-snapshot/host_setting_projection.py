"""Complete detached host values from checked-reader output, never UE memory.

The native producer must perform live reflection/range/identity gates. This
module validates/copies the canonical value tree; it cannot create an engine
ticket or validate freshness using archived JSON alone.
"""
from pathlib import Path
import json,math,struct
HERE=Path(__file__).resolve().parent
PLAN=json.loads((HERE/'host-type-plan.json').read_text())
SCHEMAS=PLAN['structures'];B=PLAN['bounds']
ROLES={0,1,10,17,20,23,28,31,32,33}
class Rejected(ValueError):pass
class Unsupported(Rejected):pass
class Budget:
    nodes=0;array_elements=0
    def tick(self,depth):
        self.nodes+=1
        if depth>B['depth']or self.nodes>B['total_nodes']:raise Rejected('projection depth/node budget')

def clone(value,shape,budget,path='',depth=0):
    budget.tick(depth);kind=shape['kind']
    if kind=='StructProperty':
        fields=SCHEMAS[shape['struct']]['fields']
        if type(value)is not dict or set(value)!={p['name']for p in fields}:raise Rejected(path+': missing/extra struct fields')
        return {p['name']:clone(value[p['name']],p,budget,path+'.'+p['name'],depth+1)for p in fields}
    if kind=='ArrayProperty':
        if type(value)is not list or len(value)>B['each_array_elements']:raise Rejected(path+': array type/count')
        budget.array_elements+=len(value)
        if budget.array_elements>B['total_array_elements']:raise Rejected(path+': total array budget')
        return [clone(v,shape['inner'],budget,path+f'[{i}]',depth+1)for i,v in enumerate(value)]
    if kind=='IntProperty':
        if type(value)is not int or not -(2**31)<=value<2**31:raise Rejected(path+': int32')
        return value
    if kind=='EnumProperty':
        if shape.get('inner',{}).get('kind')!='ByteProperty'or type(value)is not int or not 0<=value<=255:raise Rejected(path+': underlying byte enum')
        return value
    if kind=='BoolProperty':
        if type(value)is not bool:raise Rejected(path+': boolean')
        return value
    if kind in ['FloatProperty','DoubleProperty']:
        if type(value)not in [int,float]:raise Rejected(path+': numeric type')
        try:result=float(value)
        except (OverflowError,ValueError):raise Rejected(path+': float conversion')
        if not math.isfinite(result):raise Rejected(path+': nonfinite float')
        if kind=='FloatProperty':
            try:result=struct.unpack('<f',struct.pack('<f',result))[0]
            except (OverflowError,struct.error):raise Rejected(path+': float32 overflow')
            if not math.isfinite(result):raise Rejected(path+': float32 nonfinite')
        return result
    if kind=='StrProperty':
        if type(value)is not str:raise Rejected(path+': string type')
        try:utf8=value.encode('utf-8',errors='strict');utf16=value.encode('utf-16-le',errors='strict')
        except UnicodeError:raise Rejected(path+': invalid Unicode')
        if len(utf8)>B['output_utf8_string_bytes']or len(utf16)//2>B['string_utf16_units']:raise Rejected(path+': string budget')
        return value
    if kind=='SoftObjectProperty':raise Unsupported(path+': SoftObjectProperty reader unavailable; do not fabricate empty path')
    raise Unsupported(path+': unsupported property '+kind)

def project_component(source_fields,role_id):
    expected={r['source']for r in PLAN['top_source_mapping']}
    if type(source_fields)is not dict or set(source_fields)!=expected:raise Rejected('all eight exact source fields required')
    if type(role_id)is not int or role_id not in ROLES:raise Rejected('supported native female RoleId required')
    fields={r['name']:r for r in SCHEMAS['F_CharacterSetting']['fields']}
    budget=Budget();result={'RoleId':role_id}
    for pair in PLAN['top_source_mapping']:
        result[pair['target']]=clone(source_fields[pair['source']],fields[pair['target']],budget,pair['target'])
    assert len(result)==9
    encoded=json.dumps(result,ensure_ascii=False,allow_nan=False,separators=(',',':'),sort_keys=True)
    if len(encoded.encode('utf-8'))>B['output_json_bytes']:raise Rejected('JSON output budget')
    return result

def verify_two_complete_projections(first,second,role_id_before,role_id_after):
    if role_id_before!=role_id_after:raise Rejected('native role changed during read')
    a=project_component(first,role_id_before);b=project_component(second,role_id_after)
    # IEEE canonical strings retain negative zero and exact double values.
    encode=lambda v:json.dumps(v,ensure_ascii=False,allow_nan=False,separators=(',',':'),sort_keys=True)
    if encode(a)!=encode(b):raise Rejected('complete deep values changed between passes')
    return a

if __name__=='__main__':
    import argparse
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('checked_reader_json');p.add_argument('output');args=p.parse_args()
    request=json.loads(Path(args.checked_reader_json).read_text())
    result=verify_two_complete_projections(request['first_source_fields'],request['second_source_fields'],request['role_id_before'],request['role_id_after'])
    Path(args.output).write_text(json.dumps({'schema':'fd-pose-host-setting-projection/v1','values':result,
       'complete_host_values':True,'actual_runtime_binding_independently_verified':False,
       'engine_owned_setting_verified':False,'engine_binding_ticket_open':False,'setting_applied':False},ensure_ascii=False,indent=2),encoding='utf-8')
