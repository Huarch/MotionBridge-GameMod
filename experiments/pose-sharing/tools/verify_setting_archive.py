"""Exercise archive correlation using wholly synthetic values and identities."""
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
import copy,hashlib,json
import archive_setting_values as A
from collect_evidence import bounded_read
ROOT=Path(__file__).resolve().parent
from synthetic_fixture import setting_archive_fixture
appearance,metadata,correlation,native=setting_archive_fixture()
checks=[]
def summary(n,raw):
    return dict(status='ready',host_value_snapshot_complete=True,native_output='setting-value-snapshot.json',
        native_output_sha256=hashlib.sha256(raw).hexdigest(),world={k:n['identities_before']['world'][k]for k in ['pointer','index','serial']},
        **{k:n[v]for k,v in [('nonce','nonce'),('pid','pid'),('process_created','created_decimal'),('thread','thread'),
            ('trace_epoch','trace_epoch'),('last_native_sequence','last_native_sequence'),('role_id','role_id')]})
def run(label,mutate=None,expected=False,raw_override=None,summary_mutate=None,changing=False,ready=True):
    with TemporaryDirectory(prefix='value-archive-fixture-')as temp:
        home=Path(temp);source=home/'source';sample=home/'sample';source.mkdir();(sample/'metadata').mkdir(parents=True)
        n=copy.deepcopy(native)
        if mutate:mutate(n)
        raw=raw_override or (json.dumps(n,ensure_ascii=False)+'\n').encode()
        s=summary(n,raw)
        if summary_mutate:summary_mutate(s)
        m=copy.deepcopy(metadata);m['setting_values']=s
        (source/'setting-value-snapshot.json').write_bytes(raw)
        (sample/'metadata/metadata-snapshot.json').write_text(json.dumps(m),encoding='utf-8')
        if changing:
            count=0
            def changing_read(path,limit):
                nonlocal count
                data=bounded_read(path,limit)
                if Path(path).name=='setting-value-snapshot.json':
                    count+=1
                    if count==2:return data+b' '
                return data
            with patch('collect_evidence.bounded_read',changing_read):result=A.attach(source,sample,appearance,correlation)
        else:result=A.attach(source,sample,appearance,correlation)
        assert result['setting_values_attached'] is expected,(label,result)
        if expected:
            assert result['host_value_snapshot_complete'] is ready
            assert (sample/'setting-values/setting-value-snapshot.json').read_bytes()==raw
            assert A.attach(source,sample,appearance,correlation)==result
            # Immutable existing nonce must refuse a changed artifact even if its new digest is coherent.
            if ready:n['values']['CustomData']['Name']+='changed'
            else:n['error']='different rejection'
            changed=(json.dumps(n)+'\n').encode()
            m['setting_values']=summary(n,changed);(sample/'metadata/metadata-snapshot.json').write_text(json.dumps(m))
            if not ready:
                m['setting_values']['status']='rejected'
                (sample/'metadata/metadata-snapshot.json').write_text(json.dumps(m))
            (source/'setting-value-snapshot.json').write_bytes(changed)
            assert A.attach(source,sample,appearance,correlation)['setting_values_attached'] is False
        checks.append(label)
run('coherent raw archive and immutable nonce',expected=True)
for key,value in [('nonce','wrong'),('pid',1),('created_decimal','1'),('thread',1),('trace_epoch',2),('role_id',31)]:
    run('cross-frame '+key,lambda n,k=key,v=value:n.__setitem__(k,v))
run('source identity changed',lambda n:n['identities_after']['component'].__setitem__('serial',1))
run('rejected native',lambda n:n.__setitem__('status','rejected'))
run('partial canonical setting',lambda n:n['values'].pop('Colors'))
run('runtime claim rejected',lambda n:n.__setitem__('runtime_replacement_verified',True))
run('digest differs',summary_mutate=lambda s:s.__setitem__('native_output_sha256','0'*64))
run('file mutates during read',changing=True)
run('oversize file',raw_override=b' '*524289)
run('duplicate JSON field',raw_override=b'{"schema":"x","schema":"y"}')
def reject(n):n.update(status='rejected',error='typed field rejected',host_value_snapshot_complete=False,
                      values=None,full_projection_reads=0,raw_spans_unchanged=False)
run('correlated reader rejection retained without readiness',reject,expected=True,ready=False,
    summary_mutate=lambda s:s.__setitem__('status','rejected'))
def reject_wrong(n):reject(n);n['pid']=1
run('foreign reader rejection refused',reject_wrong,summary_mutate=lambda s:s.__setitem__('status','rejected'))
def reject_overclaim(n):reject(n);n['setting_applied']=True
run('reader rejection cannot claim application',reject_overclaim,summary_mutate=lambda s:s.__setitem__('status','rejected'))
def reject_missing(n):reject(n);n.pop('values')
run('reader rejection missing payload refused',reject_missing,summary_mutate=lambda s:s.__setitem__('status','rejected'))
def reject_bool_epoch(n):reject(n);n['trace_epoch']=True
run('reader rejection boolean epoch refused',reject_bool_epoch,summary_mutate=lambda s:s.__setitem__('status','rejected'))
(ROOT/'archive-verification.json').write_text(json.dumps(dict(
    checks=checks,passed=len(checks),fixture_values_synthetic=True,recorded_identity_basis=None,
    game_memory_access=False,real_full_setting_snapshot_verified=False),indent=2)+'\n')
print(f'{len(checks)} setting archive checks passed; synthetic values, no game access.')
