"""Validate diagnostic metadata against the same native appearance and trace sample."""
import json
import math
import re

EXE_HASH = '290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
LIMIT = 512 * 1024


def decode(raw):
    if len(raw) > LIMIT:
        raise ValueError('Metadata exceeds the diagnostic size limit')
    def pairs(items):
        result = {}
        for key, value in items:
            if key in result:
                raise ValueError('Duplicate metadata JSON key')
            result[key] = value
        return result
    def constant(value):
        raise ValueError('Nonfinite metadata JSON number')
    try:
        result = json.loads(raw, object_pairs_hook=pairs, parse_constant=constant)
    except RecursionError as error:
        raise ValueError('Metadata nesting exceeds the diagnostic limit') from error
    def bounded(value, depth=0):
        if depth > 24:
            raise ValueError('Metadata nesting exceeds the diagnostic limit')
        if isinstance(value, dict):
            if len(value) > 4096:
                raise ValueError('Too many metadata fields')
            for key, item in value.items():
                bounded(key, depth + 1)
                bounded(item, depth + 1)
        elif isinstance(value, list):
            if len(value) > 4096:
                raise ValueError('Too many metadata rows')
            for item in value:
                bounded(item, depth + 1)
        elif isinstance(value, str) and len(value) > 4096:
            raise ValueError('Metadata string exceeds the diagnostic limit')
        elif isinstance(value, float) and not math.isfinite(value):
            raise ValueError('Nonfinite metadata number')
    bounded(result)
    return result


def pointer(value):
    if not isinstance(value, str) or not re.fullmatch(r'0x[0-9a-fA-F]{1,16}', value) or int(value, 16) == 0:
        raise ValueError('Invalid metadata world pointer')
    return int(value, 16)


def validate(data, appearance, sample, correlation):
    if not isinstance(data, dict) or data.get('schema') != 'fd-pose-metadata-snapshot/v1':
        raise ValueError('Unsupported metadata schema')
    if correlation.get('getter_snapshot_ready') is not True or correlation.get('same_trace_sample') is not True:
        raise ValueError('Metadata requires a successful native appearance and trace correlation')
    if data.get('nonce') != sample['nonce'] or data.get('nonce') != appearance['nonce']:
        raise ValueError('Metadata sample nonce differs')
    if type(data.get('pid')) is not int or data['pid'] != sample['pid'] or data['pid'] != appearance['pid']:
        raise ValueError('Metadata process differs')
    if type(data.get('process_created')) is not str or data['process_created'] != str(sample['created']) or data['process_created'] != appearance['process_created']:
        raise ValueError('Metadata process creation token differs')
    if type(data.get('thread')) is not int or data['thread'] != sample['thread'] or data['thread'] != appearance['thread']:
        raise ValueError('Metadata sampling thread differs')
    if data.get('exe_sha256') != EXE_HASH or data.get('exe_sha256') != appearance.get('exe_sha256'):
        raise ValueError('Unsupported metadata build')
    for name in ('native_appearance_verified', 'native_trace_sample_verified', 'read_only'):
        if data.get(name) is not True:
            raise ValueError('Metadata gate missing: ' + name)
    for name in ('complete_character_setting', 'original_primary_proven', 'runtime_replacement_verified'):
        if data.get(name) is not False:
            raise ValueError('Diagnostic metadata cannot claim: ' + name)
    if not isinstance(data.get('error'), str) or len(data['error']) > 1000:
        raise ValueError('Invalid metadata error')
    anchor = sample['anchor_world']
    world = data.get('world')
    if not isinstance(world, dict) or pointer(world.get('pointer')) != pointer(anchor.get('pointer')):
        raise ValueError('Metadata world pointer differs')
    for name in ('index', 'serial'):
        if type(world.get(name)) is not int or world[name] != anchor.get(name) or world[name] != appearance['world'].get(name):
            raise ValueError('Metadata world identity differs')
    setting, spawn = data.get('setting_metadata'), data.get('spawn_layout')
    if not isinstance(setting, dict) or not isinstance(spawn, dict):
        raise ValueError('Metadata sections unavailable')
    if not data['error']:
        if setting.get('schema') != 'fd-local-setting-metadata/v1' or setting.get('read_only') is not True or setting.get('no_setting_payload_read') is not True or setting.get('complete_character_setting') is not False:
            raise ValueError('Invalid setting observation scope')
        if spawn.get('schema') != 'fd-reflected-spawn-layout/v1' or spawn.get('actor_values_read') is not False or spawn.get('original_primary_proven') is not False or spawn.get('runtime_replacement_verified') is not False:
            raise ValueError('Invalid spawn observation scope')
        classes = spawn.get('classes')
        if not isinstance(classes, list) or len(classes) > 16 or any(not isinstance(row, dict) or row.get('status') not in ('read', 'rejected') for row in classes):
            raise ValueError('Invalid reflected class status')
        if any(row['status'] == 'rejected' for row in classes):
            raise ValueError('Rejected class metadata cannot claim an error-free snapshot')
    else:
        classes = []
    return dict(schema=data['schema'], nonce=data['nonce'], pid=data['pid'],
                process_created=data['process_created'], native_gate_correlated=True,
                metadata_snapshot_ready=not data['error'], error=data['error'],
                read_class_count=sum(row['status'] == 'read' for row in classes),
                rejected_class_count=sum(row['status'] == 'rejected' for row in classes),
                complete_character_setting=False, original_primary_proven=False,
                runtime_replacement_verified=False)
