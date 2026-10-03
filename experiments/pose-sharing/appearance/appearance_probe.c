/* Read-only Playtest appearance diagnostic. No setters, hooks or account writes.
 * Official getter output is engine-owned: copy values, then free its arrays.
 * Fixed layout/ABI is restricted to the SHA-256-pinned executable below. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <bcrypt.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <math.h>
#include <io.h>

#define EXE_HASH "290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d"
#define POSE_HASH "5358883fcbc5dd96676bec737190872e1dc441f7592264f3d0569bad6a49072e"
#define APP_HASH "3d42039746ecd864c11ac9209a3f0b52d70c3901e4e95ae4f6d9d2a19e12b510"
typedef struct { const char *name; uintptr_t rva; unsigned char bytes[32]; } Spec;
#include "signatures.h"
typedef struct { void *data; int32_t num,max; } Array;
typedef struct { Array parts[4]; } Appearance;
typedef struct { uintptr_t pointer; int32_t index,serial; } Identity;
typedef struct { int32_t role; WCHAR name[33]; uint32_t count[4]; unsigned char rows[4][64*20]; } Snapshot;
typedef const void *(*CurrentRoleFn)(void *);
typedef void *(*ProxyFn)(void *);
typedef void (*AppearanceFn)(void *,const Array *,Appearance *);
typedef void (*FreeFn)(void *);
static uintptr_t image;
static WCHAR folder[2048];
static DWORD game_thread;
static int initialized,enabled;
static char init_error[96]="not_initialized",exe_hash[65];
static SRWLOCK lock=SRWLOCK_INIT;
static const int32_t roles[]={0,1,10,17,20,23,28,31,32,33};
static const WCHAR *names[]={L"Alet",L"Erika",L"Anya",L"Celia",L"Elizabeth",L"Juzi",L"Talon",L"Galatea",L"YanShi",L"ADA"};
static const unsigned strides[]={8,2,20,8};

static int readable(uintptr_t p,size_t n) {
    MEMORY_BASIC_INFORMATION m;
    if(!p || !n || p+n<p || !VirtualQuery((void*)p,&m,sizeof(m)) || m.State!=MEM_COMMIT || (m.Protect&(PAGE_GUARD|PAGE_NOACCESS)))return 0;
    return p+n<=(uintptr_t)m.BaseAddress+m.RegionSize;
}
static int executable(uintptr_t p,size_t n) {
    MEMORY_BASIC_INFORMATION m;
    if(!readable(p,n) || !VirtualQuery((void*)p,&m,sizeof(m)))return 0;
    DWORD x=m.Protect&0xff;
    return x==PAGE_EXECUTE_READ || x==PAGE_EXECUTE_READWRITE || x==PAGE_EXECUTE_WRITECOPY;
}
static uintptr_t ptr(uintptr_t p) {uintptr_t v=0;if(readable(p,sizeof(v)))memcpy(&v,(void*)p,sizeof(v));return v;}
static int32_t i32(uintptr_t p) {int32_t v=-1;if(readable(p,sizeof(v)))memcpy(&v,(void*)p,sizeof(v));return v;}
static uint32_t u32(uintptr_t p) {uint32_t v=0;if(readable(p,sizeof(v)))memcpy(&v,(void*)p,sizeof(v));return v;}
#ifdef FD_APPEARANCE_PROBE_TEST
static uintptr_t test_table;
static uintptr_t table(void) {return test_table;}
#else
static uintptr_t table(void) {return image+0xb46f240;}
#endif
static Identity identity(uintptr_t p) {
    Identity empty={0,0,0};
    if(!readable(p,40) || (u32(p+8)&0x18000u))return empty;
    int32_t index=i32(p+12),count=i32(table()+20);
    if(index<0 || index>=count || count>2000000)return empty;
    uintptr_t chunk=ptr(ptr(table())+(index/65536)*8),item=chunk+(index%65536)*24;
    if(ptr(item+8)!=p || i32(item+16)<0)return empty;
    Identity result={p,index,i32(item+16)};return result;
}
static int same(Identity a) {Identity b=identity(a.pointer);return b.pointer && b.index==a.index && b.serial==a.serial;}
static int derives(uintptr_t p,uintptr_t cls) {
    if(!identity(p).pointer || !identity(cls).pointer)return 0;
    uintptr_t type=ptr(p+16);
    for(unsigned n=0;n<32 && identity(type).pointer;n++) {if(type==cls)return 1;type=ptr(type+0x40);}
    return 0;
}
static int hash_file(const WCHAR *path,char out[65]) {
    BCRYPT_ALG_HANDLE a=NULL;BCRYPT_HASH_HANDLE h=NULL;HANDLE f=INVALID_HANDLE_VALUE;
    BYTE *obj=NULL,*buf=NULL,digest[32];DWORD length=0,used=0,n=0;int okay=0;
    if(BCryptOpenAlgorithmProvider(&a,BCRYPT_SHA256_ALGORITHM,NULL,0)<0)goto done;
    if(BCryptGetProperty(a,BCRYPT_OBJECT_LENGTH,(PUCHAR)&length,sizeof(length),&used,0)<0)goto done;
    obj=malloc(length);buf=malloc(1024*1024);if(!obj || !buf)goto done;
    if(BCryptCreateHash(a,&h,obj,length,NULL,0,0)<0)goto done;
    f=CreateFileW(path,GENERIC_READ,FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE,NULL,OPEN_EXISTING,FILE_FLAG_SEQUENTIAL_SCAN,NULL);
    if(f==INVALID_HANDLE_VALUE)goto done;
    for(;;) {if(!ReadFile(f,buf,1024*1024,&n,NULL))goto done;if(!n)break;if(BCryptHashData(h,buf,n,0)<0)goto done;}
    if(BCryptFinishHash(h,digest,32,0)<0)goto done;
    for(unsigned k=0;k<32;k++)snprintf(out+2*k,3,"%02x",digest[k]);okay=1;
done:
    if(f!=INVALID_HANDLE_VALUE)CloseHandle(f);if(h)BCryptDestroyHash(h);if(a)BCryptCloseAlgorithmProvider(a,0);free(obj);free(buf);return okay;
}
/* Preserve the public entry. Permit only the exact shipped LocalUnlocks build,
 * including its immutable .text landing address, not arbitrary detours. */
static int guard_entry(unsigned index,int allow_overlay) {
    const Spec *s=&specs[index];uintptr_t address=image+s->rva;
    if(!executable(address,32))return 0;
    if(!memcmp((void*)address,s->bytes,32))return 1;
    if(!allow_overlay || *(unsigned char*)address!=0xe9 || memcmp((void*)(address+5),s->bytes+5,27))return 0;
    int32_t rel;memcpy(&rel,(void*)(address+1),4);uintptr_t destination=address+5+rel;
    if(!executable(destination,14))return 0;
    if(!memcmp((void*)destination,"\xff\x25\0\0\0\0",6))destination=ptr(destination+6);
    if(!executable(destination,32))return 0;
    HMODULE owner=NULL;WCHAR path[2048];char digest[65];
    if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,(LPCWSTR)destination,&owner))return 0;
    DWORD size=GetModuleFileNameW(owner,path,2048);if(!size || size>=2048)return 0;
    WCHAR *base=wcsrchr(path,L'\\');if(!base)return 0;
    const WCHAR *expected=index==1?L"fd_pose_unlock_v04.dll":L"fd_appearance_local_v02.dll";
    const char *hash=index==1?POSE_HASH:APP_HASH;
    if(_wcsicmp(base+1,expected) || !hash_file(path,digest) || strcmp(digest,hash))return 0;
    /* The landing address must be unchanged executable image bytes on disk. */
    IMAGE_DOS_HEADER *dos=(IMAGE_DOS_HEADER*)owner;
    if(!readable((uintptr_t)dos,sizeof(*dos)) || dos->e_magic!=IMAGE_DOS_SIGNATURE)return 0;
    IMAGE_NT_HEADERS64 *nt=(IMAGE_NT_HEADERS64*)((unsigned char*)owner+dos->e_lfanew);
    if(!readable((uintptr_t)nt,sizeof(*nt)) || nt->Signature!=IMAGE_NT_SIGNATURE)return 0;
    IMAGE_SECTION_HEADER *sec=IMAGE_FIRST_SECTION(nt);uintptr_t rva=destination-(uintptr_t)owner;
    for(unsigned n=0;n<nt->FileHeader.NumberOfSections;n++) {
        if(!readable((uintptr_t)&sec[n],sizeof(sec[n])))return 0;
        if(rva>=sec[n].VirtualAddress && rva+32<=sec[n].VirtualAddress+sec[n].SizeOfRawData && (sec[n].Characteristics&IMAGE_SCN_MEM_EXECUTE)) {
            FILE *f=_wfopen(path,L"rb");unsigned char expected_bytes[32];if(!f)return 0;
            int result=_fseeki64(f,(int64_t)(sec[n].PointerToRawData+rva-sec[n].VirtualAddress),SEEK_SET)==0 && fread(expected_bytes,1,32,f)==32;
            fclose(f);return result && !memcmp((void*)destination,expected_bytes,32);
        }
    }
    return 0;
}
static int array_basic(const Array *a,unsigned stride) {
    return a->num>=0 && a->num<=100000 && a->max>=a->num && a->max<=100000 && (!a->num || readable((uintptr_t)a->data,(size_t)a->num*stride));
}
static int copy_role(const void *borrowed,Snapshot *out) {
    if(!readable((uintptr_t)borrowed,40))return 0;
    int32_t id=i32((uintptr_t)borrowed+24);Array name;memcpy(&name,(unsigned char*)borrowed+8,sizeof(name));
    if(name.num<2 || name.num>32 || !array_basic(&name,2) || ((WCHAR*)name.data)[name.num-1])return 0;
    /* RoleID is the canonical identity. Name is the native getter's own lookup
     * key, not an enum or actor class spelling. Preserve aliases exactly. */
    for(int32_t n=0;n<name.num-1;n++)if(((WCHAR*)name.data)[n]<0x20)return 0;
    for(unsigned n=0;n<10;n++)if(roles[n]==id) {
        out->role=id;memcpy(out->name,name.data,(size_t)name.num*2);return 1;
    }
    return 0;
}
static int copy_appearance(const Appearance *value,Snapshot *out) {
    for(unsigned k=0;k<4;k++) {
        const Array *a=&value->parts[k];
        if(!array_basic(a,strides[k]) || a->num>64)return 0;
        for(int32_t i=0;i<a->num;i++) {
            unsigned char *row=(unsigned char*)a->data+(size_t)i*strides[k];
            if(k==1) {if(row[1]>1)return 0;}
            else for(unsigned f=0;f<(k==2?4u:1u);f++) {
                float number;memcpy(&number,row+4+f*4,4);
                if(!isfinite(number) || fabsf(number)>1000000.0f)return 0;
            }
        }
        out->count[k]=(uint32_t)a->num;
        if(a->num)memcpy(out->rows[k],a->data,(size_t)a->num*strides[k]);
    }
    return 1;
}
static int release_appearance(Appearance *value,FreeFn free_engine) {
    /* Free every unique valid engine-owned allocation, including empty arrays
     * with capacity. Do not pass a corrupt/unknown pointer to engine Free. */
    int okay=1;void *seen[4]={0};unsigned used=0;
    for(unsigned k=0;k<4;k++) {
        Array *a=&value->parts[k];void *data=a->data;
        if(!data)continue;
        if(a->max<0 || a->max>100000 || !readable((uintptr_t)data,1)) {okay=0;continue;}
        int duplicate=0;for(unsigned n=0;n<used;n++)if(seen[n]==data)duplicate=1;
        if(duplicate) {okay=0;continue;}
        seen[used++]=data;free_engine(data);
    }
    memset(value,0,sizeof(*value));return okay;
}
static void initialize(void) {
    if(initialized)return;initialized=1;
    HMODULE own=NULL;WCHAR exe[2048];
    if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,(LPCWSTR)(uintptr_t)&initialize,&own)) {strcpy(init_error,"module_pin_failed");return;}
    DWORD n=GetModuleFileNameW(own,folder,2048);WCHAR *last=wcsrchr(folder,L'\\');
    if(!n || n>=2048 || !last) {strcpy(init_error,"module_path_failed");return;}*last=0;
    n=GetModuleFileNameW(NULL,exe,2048);last=wcsrchr(exe,L'\\');
    if(!n || n>=2048 || !last || _wcsicmp(last+1,L"Paralogue-Win64-Shipping.exe")) {strcpy(init_error,"wrong_executable");return;}
    if(!hash_file(exe,exe_hash) || strcmp(exe_hash,EXE_HASH)) {strcpy(init_error,"unsupported_executable_sha256");return;}
    image=(uintptr_t)GetModuleHandleW(NULL);
    for(unsigned k=0;k<4;k++)if(!guard_entry(k,k==1 || k==2)) {strcpy(init_error,"unsupported_native_entry_or_overlay");return;}
    game_thread=GetCurrentThreadId();enabled=1;strcpy(init_error,"");
}
static int valid_nonce(const char *s) {
    size_t n=strlen(s);if(!n || n>64)return 0;
    for(size_t i=0;i<n;i++)if(!((s[i]>='0' && s[i]<='9') || (s[i]>='A' && s[i]<='Z') || (s[i]>='a' && s[i]<='z') || s[i]=='-' || s[i]=='_'))return 0;
    return 1;
}
static void json_wide(FILE *f,const WCHAR *text) {
    fputc('"',f);
    for(unsigned n=0;text[n];n++) {
        unsigned c=text[n];
        if(c=='"' || c=='\\') {fputc('\\',f);fputc((int)c,f);}
        else if(c>=0x20 && c<0x7f)fputc((int)c,f);
        else fprintf(f,"\\u%04x",c);
    }
    fputc('"',f);
}
static void write_result(const char *nonce,const char *error,Snapshot *s,Identity context,Identity world,Identity proxy,int role_ok,int app_ok) {
    if(!folder[0])return;
    WCHAR path[2048],tmp[2048];swprintf(path,2048,L"%ls\\appearance-snapshot.json",folder);swprintf(tmp,2048,L"%ls\\appearance-snapshot.json.tmp",folder);
    FILETIME created,exit,kernel,user;ULARGE_INTEGER stamp;stamp.QuadPart=0;
    if(GetProcessTimes(GetCurrentProcess(),&created,&exit,&kernel,&user)) {stamp.LowPart=created.dwLowDateTime;stamp.HighPart=created.dwHighDateTime;}
    FILE *f=_wfopen(tmp,L"wb");if(!f)return;
    fprintf(f,"{\"schema\":\"fd-pose-appearance-probe/v1\",\"nonce\":\"%s\",\"pid\":%lu,\"process_created\":\"%llu\",\"thread\":%lu,\"exe_sha256\":\"%s\",\"error\":\"%s\",\"read_only\":true,\"complete_character_setting\":false,\"role_read\":%s,\"customization_read\":%s,",nonce,(unsigned long)GetCurrentProcessId(),(unsigned long long)stamp.QuadPart,(unsigned long)GetCurrentThreadId(),exe_hash,error,role_ok?"true":"false",app_ok?"true":"false");
    fprintf(f,"\"context\":{\"valid\":%s,\"index\":%d,\"serial\":%d},\"world\":{\"valid\":%s,\"index\":%d,\"serial\":%d},\"proxy\":{\"valid\":%s,\"index\":%d,\"serial\":%d},",context.pointer?"true":"false",context.index,context.serial,world.pointer?"true":"false",world.index,world.serial,proxy.pointer?"true":"false",proxy.index,proxy.serial);
    if(role_ok) {
        fprintf(f,"\"role_id\":%d,\"role_name\":",s->role);json_wide(f,s->name);
        for(unsigned n=0;n<10;n++)if(roles[n]==s->role) {
            fputs(",\"canonical_role_name\":",f);json_wide(f,names[n]);
            fprintf(f,",\"name_matches_canonical\":%s,",_wcsicmp(s->name,names[n])?"false":"true");break;
        }
    }
    fprintf(f,"\"missing\":[\"SuitID\",\"SuitState\",\"DIYState\",\"script_deep_copy_contract\",\"RoomRolesList_target_setting_and_stat\"],\"customization_arrays\":[");
    if(app_ok)for(unsigned k=0;k<4;k++) {
        fprintf(f,"%s{\"part\":%u,\"count\":%u,\"stride\":%u,\"hex\":\"",k?",":"",k,s->count[k],strides[k]);
        for(unsigned n=0;n<s->count[k]*strides[k];n++)fprintf(f,"%02x",s->rows[k][n]);fputs("\"}",f);
    }
    fputs("]}\n",f);int okay=fflush(f)==0;intptr_t fd=_fileno(f);if(okay)okay=FlushFileBuffers((HANDLE)_get_osfhandle((int)fd))!=0;if(fclose(f))okay=0;
    if(okay)MoveFileExW(tmp,path,MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH);
}
__declspec(dllexport) int appearance_capture(void *lua) {
    (void)lua;AcquireSRWLockExclusive(&lock);initialize();
    WCHAR request[2048];swprintf(request,2048,L"%ls\\appearance-request.txt",folder);
    char line[512],magic[16],nonce[65],extra;unsigned long long p=0,w=0,pc=0,rc=0,wc=0;FILE *f=_wfopen(request,L"rb");
    if(!f) {ReleaseSRWLockExclusive(&lock);return 0;}
    size_t bytes=fread(line,1,sizeof(line)-1,f);int end=fgetc(f);fclose(f);line[bytes]=0;
    int fields=sscanf(line,"%15s %64s %llx %llx %llx %llx %llx %c",magic,nonce,&p,&w,&pc,&rc,&wc,&extra);
    if(end!=EOF || fields!=7 || strcmp(magic,"FDAP1") || !valid_nonce(nonce)) {ReleaseSRWLockExclusive(&lock);return 0;}
    Snapshot snapshot={0};Identity context={0},world={0},proxy={0};const char *error="";int role_ok=0,app_ok=0;
    if(!enabled) {error=init_error;goto done;}
    if(game_thread!=GetCurrentThreadId()) {error="wrong_sampling_thread";goto done;}
    for(unsigned k=0;k<4;k++)if(!guard_entry(k,k==1 || k==2)) {error="native_entry_changed";goto done;}
    context=identity((uintptr_t)p);world=identity((uintptr_t)w);
    if(!context.pointer || !world.pointer || !derives(p,pc) || !derives(w,wc) || (u32(p+8)&0x10u)) {error="invalid_context_or_world_identity";goto done;}
    /* Actor -> persistent level -> owning world: corroborate the Lua GetWorld.
     * World ownership layouts other than this exact route are rejected. */
    uintptr_t level=ptr(p+32);
    if(!identity(level).pointer || ptr(level+32)!=(uintptr_t)w) {error="context_world_outer_mismatch";goto done;}
    void *selected=((ProxyFn)(image+specs[0].rva))((void*)(uintptr_t)p);
    proxy=identity((uintptr_t)selected);
    if(!proxy.pointer || !derives(proxy.pointer,rc) || !readable(proxy.pointer+0x1e8,sizeof(void*)) || !ptr(proxy.pointer+0x1e8)) {error="local_roles_proxy_unavailable";goto done;}
    const void *borrowed=((CurrentRoleFn)(image+specs[1].rva))(selected);
    role_ok=copy_role(borrowed,&snapshot);borrowed=NULL;
    if(!role_ok) {error="current_role_invalid";goto done;}
    Array name={snapshot.name,(int32_t)wcslen(snapshot.name)+1,(int32_t)wcslen(snapshot.name)+1};Appearance output={0};
    ((AppearanceFn)(image+specs[2].rva))(selected,&name,&output);
    app_ok=copy_appearance(&output,&snapshot);
    int released=release_appearance(&output,(FreeFn)(image+specs[3].rva));
    if(!released) {app_ok=0;error="getter_output_release_contract_invalid";goto done;}
    if(!app_ok) {error="customization_values_invalid";goto done;}
    if(!same(context) || !same(world) || !same(proxy)) {role_ok=app_ok=0;error="sampling_identity_changed";goto done;}
    Snapshot verify={0};borrowed=((CurrentRoleFn)(image+specs[1].rva))(selected);
    if(!copy_role(borrowed,&verify) || verify.role!=snapshot.role || wcscmp(verify.name,snapshot.name)) {role_ok=app_ok=0;error="current_role_changed_during_sample";}
    borrowed=NULL;
done:
    write_result(nonce,error,&snapshot,context,world,proxy,role_ok,app_ok);ReleaseSRWLockExclusive(&lock);return 0;
}
#ifdef FD_APPEARANCE_PROBE_TEST
/* Only the separate fixture DLL exports test entry points. */
__declspec(dllexport) int probe_test_role(const void *row,Snapshot *out) {return copy_role(row,out);}
__declspec(dllexport) int probe_test_copy(const Appearance *in,Snapshot *out) {return copy_appearance(in,out);}
__declspec(dllexport) int probe_test_release(Appearance *in,FreeFn fn) {return release_appearance(in,fn);}
__declspec(dllexport) void probe_test_table(uintptr_t p) {test_table=p;}
__declspec(dllexport) Identity probe_test_identity(uintptr_t p) {return identity(p);}
#endif
