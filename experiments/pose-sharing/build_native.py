"""Build an isolated helper against the locally available matching UE4SS SDK."""
from pathlib import Path
import subprocess, xml.etree.ElementTree as ET, os, json, hashlib, shutil
ROOT=Path(__file__).resolve().parent
REPO=ROOT.parents[1]
SDK=Path(os.environ.get('UE4SS_SDK_ROOT',str(REPO/'.artifacts/ue4ss-fork-diagnostic')))
BUILD=ROOT/'_build';BUILD.mkdir(exist_ok=True)
OUT=ROOT/'payload/Scripts';OUT.mkdir(parents=True,exist_ok=True)
ns={'v':'http://schemas.microsoft.com/developer/msbuild/2003'}
project=ET.parse(SDK/'b/cppmods/KismetDebuggerMod/KismetDebuggerMod.vcxproj')
group=next(g for g in project.findall('v:ItemDefinitionGroup',ns) if 'Game__Shipping__Win64' in g.get('Condition',''))
cc=group.find('v:ClCompile',ns)
def includes(s):
    for p in s.split(';'):
        if not p or p.startswith('%'):continue
        p=p.replace('X:\\',str(SDK)+'\\')
        if Path(p).is_dir():yield p
inc=list(includes(cc.find('v:AdditionalIncludeDirectories',ns).text))
MINHOOK=ROOT/'vendor/minhook'
inc.append(str(MINHOOK/'include'))
inc.append(str(SDK/'build_diagnostic/_deps/fmt-src/include'))
for dep in (SDK/'build_diagnostic/_deps').iterdir():
    if (dep/'include').is_dir():inc.append(str(dep/'include'))
    if dep.is_dir():inc.append(str(dep))
inc.extend(str(p) for p in (SDK/'build_diagnostic/_deps/zydis-src/dependencies/zycore/include',SDK/'build_diagnostic/_deps/zydis-build/zycore') if p.is_dir())
defines=[d for d in cc.find('v:PreprocessorDefinitions',ns).text.split(';') if d and not d.startswith('%') and not any(k in d for k in ('CMAKE_INTDIR','KismetDebuggerMod_EXPORTS'))]
vs=Path(subprocess.check_output([r'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe','-latest','-property','installationPath'],text=True).strip())
bat=vs/'VC/Auxiliary/Build/vcvars64.bat'
runner=BUILD/'compiler-env.cmd'
runner.write_text(f'@echo off\ncall "{bat}" >nul\nif errorlevel 1 exit /b 1\nset\n',encoding='utf-8')
result=subprocess.run(['cmd.exe','/d','/c',str(runner)],capture_output=True,text=True,check=True)
env=dict(os.environ)
for line in result.stdout.splitlines():
    if '=' in line:
        k,v=line.split('=',1);env[k]=v
compiler=next(Path(p)/'cl.exe' for p in env['Path'].split(';') if (Path(p)/'cl.exe').is_file())
llvm=shutil.which('clang-cl') or shutil.which('clang')
compiler=Path(llvm or compiler)
if llvm and compiler.name.lower()=='clang.exe' and compiler.with_name('clang-22.exe').is_file():compiler=compiler.with_name('clang-22.exe')
lib=SDK/'b/Game__Shipping__Win64/lib'
common=['/nologo','/std:c++20','/permissive-','/Zc:__cplusplus','/utf-8','/wd4582','/wd4583','/EHsc','/O2','/MD','/W4','/D_CRT_SECURE_NO_WARNINGS',*[f'/D{d}' for d in defines],*[f'/I{p}' for p in inc]]
dll=OUT/'fd_pose_trace.dll'
driver=['--no-default-config','--target=x86_64-pc-windows-msvc','--driver-mode=cl'] if llvm and compiler.name.startswith('clang-') else []
vendor_objects=[]
for source in ('buffer.c','hook.c','trampoline.c','hde/hde64.c'):
    obj=BUILD/(Path(source).stem+'.obj')
    cflags=[flag for flag in common if not flag.startswith(('/std:','/permissive-','/EHsc'))]
    r=subprocess.run([str(compiler),*driver,*cflags,'/TC','/c',str(MINHOOK/'src'/source),f'/Fo{obj}'],env=env,cwd=BUILD,text=True,encoding='utf-8',errors='replace',capture_output=True)
    (BUILD/(Path(source).stem+'-compile.log')).write_text(r.stdout+r.stderr,encoding='utf-8')
    if r.returncode:
        print((r.stdout+r.stderr)[-4000:]);raise SystemExit(r.returncode)
    vendor_objects.append(str(obj))
cmd=[str(compiler),*driver,*common,'/LD',str(ROOT/'native/probe.cpp'),f'/Fo{BUILD}/probe.obj',f'/Fe{dll}','/link',*vendor_objects,str(lib/'UE4SS.lib'),'bcrypt.lib',f'/IMPLIB:{BUILD}/probe.lib']
r=subprocess.run(cmd,env=env,cwd=BUILD,text=True,encoding='utf-8',errors='replace',capture_output=True)
(BUILD/'compile.log').write_text(r.stdout+r.stderr,encoding='utf-8')
if r.returncode:
    print((r.stdout+r.stderr)[-6000:]);raise SystemExit(r.returncode)
print('Native DLL compiled; compiler diagnostics saved privately.')
fixture=BUILD/'trace-fixture.exe'
fixture_cmd=[str(compiler),*driver,*common,'/UNDEBUG',str(ROOT/'native/observer_fixture.cpp'),f'/Fo{BUILD}/trace-fixture.obj',f'/Fe{fixture}','/link','bcrypt.lib']
r=subprocess.run(fixture_cmd,env=env,cwd=BUILD,text=True,encoding='utf-8',errors='replace',capture_output=True)
(BUILD/'fixture-compile.log').write_text(r.stdout+r.stderr,encoding='utf-8')
if r.returncode:
    print((r.stdout+r.stderr)[-4000:]);raise SystemExit(r.returncode)
r=subprocess.run([str(fixture)],cwd=BUILD,env=env,text=True,capture_output=True)
if r.returncode:
    print(r.stdout+r.stderr);raise SystemExit(r.returncode)
verification=json.loads(r.stdout)
(ROOT/'observer-verification.json').write_text(json.dumps(verification,indent=2)+'\n',encoding='utf-8')
print(verification)
report={'candidate':'source-context-binding-readonly-diagnostic-0.1.7','compiled':True,'dll_sha256':hashlib.sha256(dll.read_bytes()).hexdigest(),'runtime_verified':False,'sdk_commit':subprocess.check_output(['git','-C',str(SDK),'rev-parse','HEAD'],text=True).strip(),'runtime_required_sha256':'fe439e413adeb048b38243a0e3ea878459b7f879237e20b56845ea121f5316e5','shared_vendor_unchanged':True}
(ROOT/'native-build.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
