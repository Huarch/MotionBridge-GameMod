"""Strict native value artifact validation and metadata/SHA correlation, offline.

This validates a host-owned value projection, never native OwnedSetting ABI.
"""
from pathlib import Path
import argparse,hashlib,json,re
import host_setting_projection as H

def integer(v,lo,hi):return type(v)is int and lo<=v<=hi
def identity(v):
    return type(v)is dict and v.get('valid')is True and type(v.get('pointer'))is str and re.fullmatch(r'0x[0-9a-f]+',v['pointer']) and integer(v.get('index'),0,2000000)and integer(v.get('serial'),0,0x7fffffff)
def same(a,b):return identity(a)and identity(b)and all(a[k]==b[k]for k in ['pointer','index','serial'])
def strict(raw):
    if type(raw)is not bytes or len(raw)>524288:raise H.Rejected('value artifact byte budget')
    def pairs(items):
        result={}
        for k,v in items:
            if k in result:raise H.Rejected('duplicate JSON key')
            result[k]=v
        return result
    def invalid(v):raise H.Rejected('nonfinite JSON token '+v)
    return json.loads(raw.decode('utf-8',errors='strict'),object_pairs_hook=pairs,parse_constant=invalid)
def validate(raw,summary=None,appearance=None):
    n=strict(raw)
    if type(n)is not dict or n.get('schema')!='fd-pose-setting-value-snapshot/v1':raise H.Rejected('native value schema')
    if n.get('status')!='ready'or n.get('error')!='':raise H.Rejected('native value reader rejected')
    for k,v in {'read_only':True,'host_value_snapshot_complete':True,'complete_character_setting':False,
                'engine_lifecycle_abi_verified':False,'engine_binding_ticket_open':False,'setting_applied':False,
                'engine_setting_constructed':False,'runtime_replacement_verified':False,
                'full_projection_reads':2,'raw_spans_unchanged':True}.items():
        if type(n.get(k))is not type(v)or n[k]!=v:raise H.Rejected('native completeness/scope flag '+k)
    if not(integer(n.get('pid'),1,0xffffffff)and integer(n.get('thread'),1,0xffffffff)and integer(n.get('trace_epoch'),1,0x7fffffff)
       and integer(n.get('last_native_sequence'),1,0x7fffffffffffffff)and type(n.get('nonce'))is str
       and re.fullmatch(r'[A-Za-z0-9_-]{1,64}',n['nonce'])and type(n.get('created_decimal'))is str
       and re.fullmatch(r'[1-9][0-9]{0,18}',n['created_decimal'])):raise H.Rejected('native value frame')
    keys={'controller','world','pawn','component'};before=n.get('identities_before');after=n.get('identities_after')
    if type(before)is not dict or type(after)is not dict or set(before)!=keys or set(after)!=keys:raise H.Rejected('native identity set incomplete')
    for key in keys:
        b,a=before[key],after[key]
        if not(same(b,a)and b.get('identity_stable')is True and a.get('identity_stable')is True
           and same(b.get('class_identity'),a.get('class_identity'))and type(b.get('class_name'))is str
           and b['class_name']==a.get('class_name')and 0<len(b['class_name'].encode())<=256
           and type(b.get('outer_chain_matches_anchor_world'))is bool
           and b['outer_chain_matches_anchor_world']==a.get('outer_chain_matches_anchor_world')
           and type(b.get('outer_identity'))is dict and b['outer_identity']==a.get('outer_identity')):raise H.Rejected('identity/class/outer instability '+key)
    if not same(before['component']['outer_identity'],before['pawn']):raise H.Rejected('component direct outer must be local avatar')
    if not all(before[k]['outer_chain_matches_anchor_world']for k in ['controller','pawn','component']):raise H.Rejected('native source world chain')
    values=n.get('values')
    if type(values)is not dict or values.get('RoleId')!=n.get('role_id')or type(n.get('role_id'))is not int:raise H.Rejected('canonical RoleId correlation')
    source={r['source']:values.get(r['target'])for r in H.PLAN['top_source_mapping']}
    canonical=H.project_component(source,n['role_id'])
    if set(values)!=set(canonical):raise H.Rejected('canonical value target fields')
    digest=hashlib.sha256(raw).hexdigest()
    if summary is not None:
        for k,native_key in [('nonce','nonce'),('pid','pid'),('process_created','created_decimal'),('thread','thread'),
                             ('trace_epoch','trace_epoch'),('last_native_sequence','last_native_sequence'),('role_id','role_id')]:
            if summary.get(k)!=n[native_key]:raise H.Rejected('metadata/native correlation '+k)
        if (summary.get('status')!='ready'or summary.get('host_value_snapshot_complete')is not True
            or summary.get('native_output')!='setting-value-snapshot.json'or summary.get('native_output_sha256')!=digest):
            raise H.Rejected('metadata value artifact SHA/readiness mismatch')
        w=summary.get('world');b=before['world']
        if type(w)is not dict or any(w.get(k)!=b[k]for k in ['pointer','index','serial']):raise H.Rejected('metadata/native world mismatch')
    if appearance is not None:
        for k,native_key in [('nonce','nonce'),('pid','pid'),('process_created','created_decimal'),('thread','thread'),('role_id','role_id')]:
            if appearance.get(k)!=n[native_key]:raise H.Rejected('appearance/native correlation '+k)
        if appearance.get('world',{}).get('index')!=before['world']['index']or appearance.get('world',{}).get('serial')!=before['world']['serial']:raise H.Rejected('appearance/native world index serial')
        if appearance.get('context',{}).get('index')!=before['controller']['index']or appearance.get('context',{}).get('serial')!=before['controller']['serial']:raise H.Rejected('appearance/native controller context')
    return {'schema':'fd-pose-setting-value-validation/v1','ready':True,'host_value_snapshot_complete':True,
            'complete_character_setting':False,'engine_owned_setting_verified':False,'engine_binding_ticket_open':False,
            'setting_applied':False,'native_output_sha256':digest,'value_field_count':9,'nonce':n['nonce'],'pid':n['pid'],
            'process_created':n['created_decimal'],'thread':n['thread'],'role_id':n['role_id'],
            'external_metadata_correlated':summary is not None,'appearance_correlated':appearance is not None}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('native_json');p.add_argument('--summary');p.add_argument('--appearance');p.add_argument('--output');args=p.parse_args()
    result=validate(Path(args.native_json).read_bytes(),json.loads(Path(args.summary).read_text())if args.summary else None,
                    json.loads(Path(args.appearance).read_text())if args.appearance else None)
    output=json.dumps(result,indent=2)
    if args.output:Path(args.output).write_text(output,encoding='utf-8')
    else:print(output)
