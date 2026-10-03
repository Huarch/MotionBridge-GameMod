"""Exercise cross-sample/world rejection without reading any game process."""
from copy import deepcopy
import json
from pathlib import Path
from validate_metadata_snapshot import decode, validate, EXE_HASH

root = Path(__file__).resolve().parent
created = 134354732690277898
world = dict(pointer='0x1234', index=42, serial=5)
sample = dict(nonce='fixture-1', pid=123, created=created, thread=7, anchor_world=world)
appearance = dict(nonce='fixture-1', pid=123, process_created=str(created), thread=7,
                  world=world, exe_sha256=EXE_HASH)
correlation = dict(getter_snapshot_ready=True, same_trace_sample=True)
data = dict(schema='fd-pose-metadata-snapshot/v1', nonce='fixture-1', pid=123,
            process_created=str(created), thread=7, exe_sha256=EXE_HASH, world=world,
            native_appearance_verified=True, native_trace_sample_verified=True,
            read_only=True, complete_character_setting=False, original_primary_proven=False, runtime_replacement_verified=False,
            error='', setting_metadata=dict(schema='fd-local-setting-metadata/v1', read_only=True,
            no_setting_payload_read=True, complete_character_setting=False),
            spawn_layout=dict(schema='fd-reflected-spawn-layout/v1', actor_values_read=False,
            original_primary_proven=False, runtime_replacement_verified=False,
            classes=[dict(status='read')]))
result = validate(decode(json.dumps(data).encode()), appearance, sample, correlation)
assert result['native_gate_correlated'] and result['read_class_count'] == 1
assert not result['complete_character_setting'] and not result['original_primary_proven']
checks = ['exact FILETIME and same native sample accepted without claiming complete setting']
for key, value in [('nonce', 'old'), ('pid', 124), ('process_created', str(created + 1)),
                   ('thread', 8), ('world', dict(pointer='0x1234', index=42, serial=6)),
                   ('world', dict(pointer='0x9999', index=42, serial=5)),
                   ('complete_character_setting', True), ('original_primary_proven', True),
                   ('runtime_replacement_verified', True),
                   ('spawn_layout', dict(schema='fd-reflected-spawn-layout/v1', actor_values_read=False,
                    original_primary_proven=False, runtime_replacement_verified=False, classes=[dict(status='rejected')]))]:
    changed = deepcopy(data)
    changed[key] = value
    try:
        validate(changed, appearance, sample, correlation)
    except ValueError:
        pass
    else:
        raise AssertionError('accepted mismatch ' + key)
checks.append('wrong nonce/process/creation/thread/world and false completion claims rejected')
try:
    validate(data, appearance, sample, dict(getter_snapshot_ready=False, same_trace_sample=True))
except ValueError:
    pass
else:
    raise AssertionError('accepted failed native getter gate')
for raw in [b'{"a":1,"a":2}', b'{"a":NaN}', b'{"a":Infinity}']:
    try:
        decode(raw)
    except ValueError:
        pass
    else:
        raise AssertionError('accepted ambiguous JSON')
checks.append('failed getter, duplicate keys and nonfinite JSON rejected')
report = dict(passed=True, scope='synthetic artifact validation', runtime_verified=False, checks=checks)
(root/'metadata-snapshot-verification.json').write_text(json.dumps(report, indent=2), encoding='utf-8')
print(json.dumps(report))
