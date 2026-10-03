"""Meaningful bounded-copy/ownership checks in this Python process only."""
from pathlib import Path
import ctypes as c,json,math,struct
ROOT=Path(__file__).resolve().parent
d=c.CDLL(str(ROOT/'_build/appearance-fixture.dll'))
class Array(c.Structure):
    _fields_=[('data',c.c_void_p),('num',c.c_int32),('max',c.c_int32)]
class Appearance(c.Structure):
    _fields_=[('parts',Array*4)]
class Snapshot(c.Structure):
    _fields_=[('role',c.c_int32),('name',c.c_wchar*33),('count',c.c_uint32*4),('rows',(c.c_ubyte*(64*20))*4)]
class Identity(c.Structure):
    _fields_=[('pointer',c.c_size_t),('index',c.c_int32),('serial',c.c_int32)]
d.probe_test_role.argtypes=[c.c_void_p,c.POINTER(Snapshot)];d.probe_test_role.restype=c.c_int
d.probe_test_copy.argtypes=[c.POINTER(Appearance),c.POINTER(Snapshot)];d.probe_test_copy.restype=c.c_int
Free=c.CFUNCTYPE(None,c.c_void_p)
d.probe_test_release.argtypes=[c.POINTER(Appearance),Free];d.probe_test_release.restype=c.c_int
d.probe_test_table.argtypes=[c.c_size_t]
d.probe_test_identity.argtypes=[c.c_size_t];d.probe_test_identity.restype=Identity
checks=[]

name=c.create_unicode_buffer('Galatea');row=c.create_string_buffer(40)
c.memmove(c.addressof(row)+8,c.byref(Array(c.addressof(name),8,8)),16)
c.c_int32.from_address(c.addressof(row)+24).value=31
out=Snapshot();assert d.probe_test_role(row,c.byref(out))==1 and out.role==31 and out.name=='Galatea'
name[0]='X';alias=Snapshot();assert out.name=='Galatea' and d.probe_test_role(row,c.byref(alias))==1 and alias.name=='Xalatea'
name[0]='G';c.c_int32.from_address(c.addressof(row)+24).value=99
assert d.probe_test_role(row,c.byref(Snapshot()))==0
assert d.probe_test_role(1,c.byref(Snapshot()))==0
checks.append('borrowed role copied immediately; native name aliases preserved independently of enum spelling; unknown ID/unreadable row rejected')

source=[struct.pack('<B3xf',3,0.5),bytes((2,1)),struct.pack('<B3xffff',3,0.2,0.3,0.4,1),struct.pack('<if',23,0.25)]
buffers=[c.create_string_buffer(x) for x in source];a=Appearance()
for k,(buffer,stride) in enumerate(zip(buffers,(8,2,20,8))):a.parts[k]=Array(c.addressof(buffer),1,1)
out=Snapshot();assert d.probe_test_copy(c.byref(a),c.byref(out))==1
before=[bytes(out.rows[k])[:len(source[k])] for k in range(4)];assert before==source
for buffer in buffers:c.memset(buffer,0,c.sizeof(buffer))
assert [bytes(out.rows[k])[:len(source[k])] for k in range(4)]==source
checks.append('all four POD arrays independently copied; source mutation cannot alter snapshot')
for buffer,data in zip(buffers,source):c.memmove(buffer,data,len(data))
for invalid in (65,-1):
    old=a.parts[0].num;a.parts[0].num=invalid
    assert d.probe_test_copy(c.byref(a),c.byref(Snapshot()))==0;a.parts[0].num=old
a.parts[1].max=0;assert d.probe_test_copy(c.byref(a),c.byref(Snapshot()))==0;a.parts[1].max=1
c.c_float.from_address(c.addressof(buffers[0])+4).value=math.nan
assert d.probe_test_copy(c.byref(a),c.byref(Snapshot()))==0
c.memmove(buffers[0],source[0],8)
buffers[1][1]=b'\x02';assert d.probe_test_copy(c.byref(a),c.byref(Snapshot()))==0;buffers[1][1]=b'\x01'
old=a.parts[2].data;a.parts[2].data=1;assert d.probe_test_copy(c.byref(a),c.byref(Snapshot()))==0;a.parts[2].data=old
checks.append('oversized/negative counts, invalid capacity, NaN, invalid boolean and unreadable storage rejected')
released=[]
@Free
def free(pointer):released.append(pointer)
assert d.probe_test_release(c.byref(a),free)==1 and len(released)==4 and len(set(released))==4
assert all(not part.data and part.num==0 and part.max==0 for part in a.parts)
a.parts[0]=Array(c.addressof(buffers[0]),1,1);a.parts[1]=Array(c.addressof(buffers[0]),1,1)
released.clear();assert d.probe_test_release(c.byref(a),free)==0 and released==[c.addressof(buffers[0])]
a.parts[0]=Array(1,1,1);released.clear();assert d.probe_test_release(c.byref(a),free)==0 and not released
checks.append('engine free contract releases each unique output once, rejects suspect allocations, clears local output')

table=c.create_string_buffer(32);chunks=(c.c_void_p*1)();items=c.create_string_buffer(24*8);obj=c.create_string_buffer(80)
chunks[0]=c.addressof(items);c.c_void_p.from_address(c.addressof(table)).value=c.addressof(chunks)
c.c_int32.from_address(c.addressof(table)+20).value=8
c.c_int32.from_address(c.addressof(obj)+12).value=3
c.c_void_p.from_address(c.addressof(items)+3*24+8).value=c.addressof(obj)
c.c_int32.from_address(c.addressof(items)+3*24+16).value=71
d.probe_test_table(c.addressof(table));identity=d.probe_test_identity(c.addressof(obj))
assert (identity.pointer,identity.index,identity.serial)==(c.addressof(obj),3,71)
c.c_int32.from_address(c.addressof(items)+3*24+16).value=72
assert d.probe_test_identity(c.addressof(obj)).serial!=identity.serial
c.c_uint32.from_address(c.addressof(obj)+8).value=0x8000
assert not d.probe_test_identity(c.addressof(obj)).pointer
c.c_uint32.from_address(c.addressof(obj)+8).value=0
c.c_void_p.from_address(c.addressof(items)+3*24+8).value=None
assert not d.probe_test_identity(c.addressof(obj)).pointer
checks.append('object index/serial evidence rejects destroyed and stale slots and detects recycled identities')

(ROOT/'_build/appearance-request.txt').write_text('FDAP1 offline-test 0 0 0 0 0\n',encoding='ascii')
d.appearance_capture(None)
status=json.loads((ROOT/'_build/appearance-snapshot.json').read_text())
assert status['nonce']=='offline-test' and status['error']=='wrong_executable'
assert not status['role_read'] and not status['customization_read'] and not status['complete_character_setting']
checks.append('calling fixture from an unsupported current process rejects all getter execution and returns explicit incomplete result')
(ROOT/'verification.json').write_text(json.dumps({'passed':True,'runtime_verified':False,'scope':'private Python-process buffers and fixture DLL only; no game process or game code invoked','checks':checks},indent=2)+'\n',encoding='utf-8')
print('Passed',len(checks),'native diagnostic checks; runtime remains untested.')
