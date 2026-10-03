"""Archive full host-owned setting JSON against the already archived F7 metadata."""
from pathlib import Path
import hashlib
import json
import sys
from tempfile import TemporaryDirectory

VALUE_ROOT = Path(__file__).resolve().parent / 'setting-snapshot'

def validator():
    # This exact version's schema comes from the current Playtest usmap.
    if str(VALUE_ROOT) not in sys.path:
        sys.path.insert(0, str(VALUE_ROOT))
    from validate_setting_values import validate
    return validate

def attach(source, sample_dir, appearance, correlation):
    from collect_evidence import atomic_json, bounded_read, now
    from validate_metadata_snapshot import decode
    missing = dict(setting_values_attached=False, host_value_snapshot_complete=False)
    if correlation.get('getter_snapshot_ready') is not True:
        return missing
    try:
        metadata = decode(bounded_read(Path(sample_dir) / 'metadata/metadata-snapshot.json', 524288))
        summary = metadata.get('setting_values')
        if not isinstance(summary, dict) or summary.get('status') not in ('ready','rejected') or not summary.get('native_output_sha256'):
            return missing
        raw = bounded_read(Path(source) / 'setting-value-snapshot.json', 524288)
        if bounded_read(Path(source) / 'setting-value-snapshot.json', 524288) != raw:
            raise ValueError('Setting values changed during archive read; retry')
        validate_values = validator()
        from validate_setting_values import strict
        native = strict(raw)
        ready = summary['status'] == 'ready'
        if ready:
            validation = validate_values(raw, summary, appearance)
        else:
            # Retain a correlated reader rejection as evidence; it never grants readiness.
            if type(native) is not dict or native.get('schema') != 'fd-pose-setting-value-snapshot/v1' or native.get('status') != 'rejected':
                raise ValueError('Rejected value artifact schema/status differs')
            if summary.get('native_output') != 'setting-value-snapshot.json' or summary.get('native_output_sha256') != hashlib.sha256(raw).hexdigest():
                raise ValueError('Rejected value artifact digest differs')
            for k,v in [('nonce','nonce'),('pid','pid'),('process_created','created_decimal'),('thread','thread'),('role_id','role_id')]:
                if type(native.get(v)) is not type(appearance.get(k)) or native[v] != appearance[k]:
                    raise ValueError('Rejected value artifact frame differs: '+k)
            for k,v in dict(read_only=True,host_value_snapshot_complete=False,complete_character_setting=False,
                            engine_lifecycle_abi_verified=False,engine_binding_ticket_open=False,
                            engine_setting_constructed=False,setting_applied=False,runtime_replacement_verified=False,
                            full_projection_reads=0,raw_spans_unchanged=False).items():
                if type(native.get(k)) is not type(v) or native[k] != v:
                    raise ValueError('Rejected value artifact scope differs: '+k)
            if 'values' not in native or native['values'] is not None or not isinstance(native.get('error'),str) or len(native['error']) > 4096:
                raise ValueError('Rejected value artifact payload/error differs')
            validation=dict(ready=False,host_value_snapshot_complete=False,native_error=native['error'],
                            complete_character_setting=False,runtime_replacement_verified=False)
        anchor = correlation['trace_sample_metadata']['anchor_world']
        if type(native.get('trace_epoch')) is not int or native['trace_epoch'] != correlation['trace_sample_metadata']['session']:
            raise ValueError('Setting values trace epoch differs')
        if ready and any(native['identities_before']['world'].get(k) != anchor.get(k) for k in ('pointer','index','serial')):
            raise ValueError('Setting values native trace world differs')
        target = Path(sample_dir) / 'setting-values'
        if target.exists():
            if (target / 'setting-value-snapshot.json').read_bytes() != raw:
                raise ValueError('Archived value nonce reused with different content')
        else:
            with TemporaryDirectory(prefix='pending-values-', dir=sample_dir) as stage:
                stage = Path(stage)
                assert stage.resolve().is_relative_to(Path(sample_dir).resolve())
                (stage / 'setting-value-snapshot.json').write_bytes(raw)
                atomic_json(stage / 'setting-value-validation.json', dict(archived_at=now(),
                    native_sha256=hashlib.sha256(raw).hexdigest(), validation=validation,
                    game_memory_access=False, runtime_replacement_verified=False))
                stage.rename(target)
        return dict(setting_values_attached=True, host_value_snapshot_complete=ready,
                    setting_values_archive=str(target.resolve()), setting_values_sha256=hashlib.sha256(raw).hexdigest())
    except FileNotFoundError:
        return missing
    except (OSError, ValueError, KeyError, TypeError, RecursionError) as error:
        return dict(**missing, setting_values_error=str(error)[:250])
