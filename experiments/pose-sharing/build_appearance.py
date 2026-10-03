"""Build read-only appearance diagnostic and private fixtures; never install or run a game.
Set PLAYTEST_EXE to the matching executable; optionally set APPEARANCE_CC.
Run appearance/verify.py after building for the private-buffer checks.
"""
from pathlib import Path
import hashlib, json, os, re, shutil, struct, subprocess
ROOT=Path(__file__).resolve().parent
SOURCE=ROOT/'appearance'
exe_name=os.environ.get('PLAYTEST_EXE')
if not exe_name:
    raise SystemExit('Set PLAYTEST_EXE to the matching Playtest executable.')
EXE=Path(exe_name)
EXPECTED='290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
data=EXE.read_bytes()
assert hashlib.sha256(data).hexdigest()==EXPECTED, 'unsupported Playtest executable'
pe=struct.unpack_from('<I',data,60)[0]
assert data[pe:pe+4]==b'PE\0\0'
count=struct.unpack_from('<H',data,pe+6)[0]
optional_size=struct.unpack_from('<H',data,pe+20)[0]
section_start=pe+24+optional_size
sections=[struct.unpack_from('<IIII',data,section_start+i*40+8) for i in range(count)]
def read_rva(rva,size):
    for _,start,raw_size,raw in sections:
        if start<=rva and rva+size<=start+raw_size:
            return data[raw+rva-start:raw+rva-start+size]
    raise ValueError(hex(rva))
specs=[]
for method,rva,byte_list in re.findall(r'\{"([^"]+)",0x([0-9a-f]+),\{([^}]+)\}\}',(SOURCE/'signatures.h').read_text()):
    expected=bytes(int(x,16) for x in byte_list.split(','))
    assert len(expected)==32
    specs.append((method,int(rva,16),expected))
assert [s[0] for s in specs]==['GetRolesSystemProxy','GetCurrentRole','GetRoleAppearance','Free']
for method,rva,expected in specs:
    assert read_rva(rva,32)==expected, method
build=SOURCE/'_build';build.mkdir(exist_ok=True)
compiler=os.environ.get('APPEARANCE_CC') or shutil.which('clang')
assert compiler, 'MinGW clang is required; APPEARANCE_CC may select it explicitly'
outputs={}
for fixture in (False,True):
    out=build/'appearance-fixture.dll' if fixture else SOURCE/'fd_pose_appearance_probe_v01.dll'
    cmd=[compiler,'-std=c11','-O2','-Wall','-Wextra','-Werror','-shared',str(SOURCE/'appearance_probe.c'),'-lbcrypt','-Wl,--no-undefined','-o',str(out)]
    if fixture:cmd.insert(1,'-DFD_APPEARANCE_PROBE_TEST=1')
    subprocess.run(cmd,check=True)
    outputs[out.name]=hashlib.sha256(out.read_bytes()).hexdigest()
(SOURCE/'build-manifest.json').write_text(json.dumps({'schema':1,'read_only':True,'runtime_verified':False,'exe_sha256':EXPECTED,'compiler':Path(compiler).name,'outputs':outputs,'native_getters':{name:{'rva':hex(rva),'prologue_32':b.hex()} for name,rva,b in specs}},indent=2)+'\n',encoding='utf-8')
print('Built read-only appearance diagnostic and separate fixture DLL.')
