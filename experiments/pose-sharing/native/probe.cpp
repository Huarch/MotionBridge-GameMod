#include "guard.h"
#include "policy.h"
#include "selection_metadata.hpp"
#include "formal_selection_state.hpp"
#include <Unreal/Hooks/Hooks.hpp>
#include <Unreal/UObject.hpp>
#include <Unreal/CoreUObject/UObject/Class.hpp>
#include <Unreal/UObjectGlobals.hpp>
#include <share.h>
#include <mutex>
#include <atomic>
#include <unordered_map>
#include <sstream>
namespace U=RC::Unreal;namespace H=RC::Unreal::Hook;
static HMODULE module;static std::wstring folder;static uintptr_t image;static uint64_t creation;
static std::atomic<bool> enabled{false};static std::atomic<uint64_t> epoch{0};
static std::mutex lock;static policy::Budget budget;static FILE* stream;static bool approved,registered;
static const char* reason="uninitialized";static std::atomic<DWORD> binding_thread{};static std::string nonce;
struct Identity{uintptr_t pointer{};int32_t index{},serial{};};static Identity manager,world;
static bool readable(uintptr_t p,size_t n){MEMORY_BASIC_INFORMATION m{};return p&&n&&p+n>=p&&VirtualQuery((void*)p,&m,sizeof(m))&&m.State==MEM_COMMIT&&!(m.Protect&(PAGE_GUARD|PAGE_NOACCESS))&&((m.Protect&255)==PAGE_READONLY||(m.Protect&255)==PAGE_READWRITE||(m.Protect&255)==PAGE_WRITECOPY||(m.Protect&255)==PAGE_EXECUTE_READ||(m.Protect&255)==PAGE_EXECUTE_READWRITE||(m.Protect&255)==PAGE_EXECUTE_WRITECOPY)&&p+n<=uintptr_t(m.BaseAddress)+m.RegionSize;}
template<class T>static T read(uintptr_t p){T v{};if(readable(p,sizeof(v)))std::memcpy(&v,(void*)p,sizeof(v));return v;}
static Identity identity(uintptr_t p){if(!image||!readable(p,40)||read<uint32_t>(p+8)&0x18000u)return{};auto i=read<int32_t>(p+12),n=read<int32_t>(image+0xb46f240+20);if(i<0||i>=n||n>2000000)return{};auto chunks=read<uintptr_t>(image+0xb46f240),chunk=read<uintptr_t>(chunks+(i/65536)*8),item=chunk+(i%65536)*24;if(read<uintptr_t>(item+8)!=p)return{};return{p,i,read<int32_t>(item+16)};}
static bool same(Identity a,Identity b){return a.pointer&&a.pointer==b.pointer&&a.index==b.index&&a.serial==b.serial;}
static std::string utf8(const std::wstring&s){int n=WideCharToMultiByte(CP_UTF8,0,s.data(),int(s.size()),nullptr,0,nullptr,nullptr);std::string r(n,0);if(n)WideCharToMultiByte(CP_UTF8,0,s.data(),int(s.size()),r.data(),n,nullptr,nullptr);return r;}
static std::string full(uintptr_t p){if(!identity(p).pointer)return{};return utf8(reinterpret_cast<U::UObject*>(p)->GetFullName());}
static std::string id_json(Identity id){char b[160]{};std::sprintf(b,"{\"pointer\":\"0x%llx\",\"index\":%d,\"serial\":%d}",(unsigned long long)id.pointer,id.index,id.serial);return b;}
static void status(){FILE*f{};if(_wfopen_s(&f,(folder+L"\\trace-status.txt").c_str(),L"wb"))return;std::fprintf(f,"FDPTRACE1 %lu %llx %u %llu %llu %s %s\n",GetCurrentProcessId(),creation,enabled?1:0,budget.rows,budget.dropped,reason,nonce.empty()?"none":nonce.c_str());std::fclose(f);}
static bool emit(std::string body,bool paired=false){auto row="{\"schema\":\"fd-pose-trace/v1\",\"pid\":"+std::to_string(GetCurrentProcessId())+",\"created\":"+std::to_string(creation)+",\"session\":"+std::to_string(epoch.load())+",\"nonce\":"+policy::quote(nonce)+",\"thread\":"+std::to_string(GetCurrentThreadId())+",\"tick_ms\":"+std::to_string(GetTickCount64())+","+body+"}\n";if(!stream)return false;if(!budget.allow(GetTickCount64(),row.size(),paired)){if(budget.rows>=policy::Budget::max_rows||budget.bytes+row.size()>policy::Budget::max_bytes){enabled=false;reason="log_limit";std::fflush(stream);status();}return false;}if(std::fwrite(row.data(),1,row.size(),stream)!=row.size()){enabled=false;reason="log_write_failed";status();return false;}return true;}
struct Frame{uint32_t depth;uintptr_t c,f;uint64_t call;};static thread_local policy::Nesting nesting;static thread_local std::vector<Frame> frames;static thread_local bool busy;
static formal_selection::Journal formal_selection_journal;
static uint64_t call_sequence;struct Names{int32_t serial;std::string name,type;};static std::unordered_map<uintptr_t,Names> names;static std::unordered_map<uintptr_t,uint64_t> ticks;
static Names describe(Identity id){auto it=names.find(id.pointer);if(it!=names.end()&&it->second.serial==id.serial)return it->second;Names value{id.serial,full(id.pointer),full(read<uintptr_t>(id.pointer+16))};if(names.size()<8192)names[id.pointer]=value;return value;}
static void pre_impl(H::TCallbackIterationData<void>&,U::UObject* c,U::UFunction*f,void*params){
    if(!enabled||busy||GetCurrentThreadId()!=binding_thread)return;busy=true;std::lock_guard<std::mutex>g(lock);
    if(!enabled){busy=false;return;}auto e=epoch.load();if(nesting.epoch!=e)frames.clear();nesting.begin(e);
    if(!same(manager,identity(manager.pointer))||!same(world,identity(world.pointer))){enabled=false;reason="anchor_expired";if(stream)std::fflush(stream);status();busy=false;return;}
    auto ci=identity(uintptr_t(c)),fi=identity(uintptr_t(f));if(!ci.pointer||!fi.pointer){busy=false;return;}
    auto cls=identity(read<uintptr_t>(ci.pointer+16));if(!cls.pointer){busy=false;return;}auto type=describe(cls).name;bool nested=!frames.empty();if(!policy::relevant(type)&&!nested){busy=false;return;}auto cn=describe(ci);
    auto fn=describe(fi);auto now=GetTickCount64();if(fn.name.find("ReceiveTick")!=std::string::npos&&now-ticks[fi.pointer]<500){busy=false;return;}ticks[fi.pointer]=now;
    auto call=++call_sequence;
    const bool selection_entry=policy::object_path(fn.name)=="/Script/Angelscript.A_ClientHManager:OnHSelectCard";
    const auto selection_generation=selection_entry?formal_selection_journal.begin(e,call,{ci.pointer,ci.index,ci.serial}):0;
    auto body="\"event\":\"pre\",\"call\":"+std::to_string(call)+",\"depth\":"+std::to_string(nesting.depth)+",\"context\":"+id_json(ci)+",\"function\":"+id_json(fi)+",\"context_name\":"+policy::quote(cn.name)+",\"class_name\":"+policy::quote(cn.type)+",\"function_name\":"+policy::quote(fn.name)+",\"anchor_manager\":"+id_json(manager)+",\"anchor_world\":"+id_json(world)+",\"scope\":"+policy::quote(same(ci,manager)?"bound_manager":"observed_unattributed");
    const bool accepted=emit(body);if(accepted)frames.push_back({nesting.depth,uintptr_t(c),uintptr_t(f),call});
    if(accepted && enabled && budget.rows<policy::Budget::max_rows && budget.bytes<policy::Budget::max_bytes && policy::object_path(fn.name)=="/Script/Angelscript.A_ClientHManager:OnHSelectCard"){
        auto metadata=selection_meta::collect(f,readable,utf8,policy::quote);
        // Conservative log space estimate includes every fixed field and a 10-digit CardID.
        const auto reserve_rows=uint64_t(frames.size())+1;
        const bool can_record=enabled && reserve_rows<policy::Budget::max_rows-budget.rows && metadata.json.size()+1024*reserve_rows<policy::Budget::max_bytes-budget.bytes && (GetTickCount64()/1000!=budget.window || budget.in_window<256);
        if(can_record){
            auto card=card_id_policy::read(metadata.layout,params,readable);
            auto reading=std::string(",\"params_value_read\":")+(card.copied?"true":"false")+",\"card_read_reason\":"+policy::quote(card.reason)+",\"card_id\":"+(card.valid?std::to_string(card.value):"null");
            const bool selection_written=emit("\"event\":\"selection_metadata\",\"call\":"+std::to_string(call)+",\"context\":"+id_json(ci)+",\"function\":"+id_json(fi)+",\"function_name\":"+policy::quote(fn.name)+",\"scope\":\"observed_unattributed\",\"metadata\":{"+metadata.json+reading+"}");
            if(selection_written&&enabled)formal_selection_journal.confirm(e,selection_generation,card.valid,card.value);
        }
    }
    busy=false;
}
static void post_impl(H::TCallbackIterationData<void>&,U::UObject*c,U::UFunction*f,void*){
    if(!enabled||busy||GetCurrentThreadId()!=binding_thread)return;busy=true;std::lock_guard<std::mutex>g(lock);
    if(nesting.epoch==epoch.load()&&!frames.empty()&&frames.back().depth==nesting.depth){auto fr=frames.back();frames.pop_back();auto match=fr.c==uintptr_t(c)&&fr.f==uintptr_t(f);emit("\"event\":"+policy::quote(match?"post":"pair_mismatch")+",\"call\":"+std::to_string(fr.call)+",\"depth\":"+std::to_string(nesting.depth),true);}nesting.end();busy=false;
}
static void callback_failure(){busy=false;std::lock_guard<std::mutex>g(lock);enabled=false;reason="callback_exception";if(stream)std::fflush(stream);status();}
static void pre(H::TCallbackIterationData<void>&d,U::UObject*c,U::UFunction*f,void*p){try{pre_impl(d,c,f,p);}catch(...){callback_failure();}}
static void post(H::TCallbackIterationData<void>&d,U::UObject*c,U::UFunction*f,void*p){try{post_impl(d,c,f,p);}catch(...){callback_failure();}}

// Constructor observation: not final SpawnActor success, source index or owner.
static void construction_impl(H::TCallbackIterationData<U::UObject*>& data,const U::FStaticConstructObjectParameters&) {
    if(!enabled||busy||GetCurrentThreadId()!=binding_thread)return;
    busy=true;std::lock_guard<std::mutex>g(lock);
    if(!enabled){busy=false;return;}
    if(!same(manager,identity(manager.pointer))||!same(world,identity(world.pointer))){
        enabled=false;reason="anchor_expired";if(stream)std::fflush(stream);status();busy=false;return;
    }
    const auto& readonly_data=data;
    auto* object=readonly_data.GetCurrentResolvedReturnValue();
    auto oi=identity(uintptr_t(object));
    if(!oi.pointer){busy=false;return;}
    auto cls=identity(read<uintptr_t>(oi.pointer+16));
    if(!cls.pointer){busy=false;return;}
    // SDK IsA()/IsChildOf walks supers without a bound. Validate each class here.
    auto ancestor=cls;bool is_actor=false;
    for(unsigned level=0;level<32&&ancestor.pointer;++level){
        if(policy::object_path(full(ancestor.pointer))=="/Script/Engine.Actor"){is_actor=true;break;}
        auto* type=reinterpret_cast<U::UStruct*>(ancestor.pointer);
        ancestor=identity(uintptr_t(type->GetSuperStruct()));
    }
    if(!is_actor){busy=false;return;}
    auto outer=identity(uintptr_t(object->GetOuterPrivate()));
    auto current=outer;bool world_matches=false;unsigned hop=0;
    for(;hop<32&&current.pointer;++hop){
        if(same(current,world)){world_matches=true;break;}
        auto* obj=reinterpret_cast<U::UObject*>(current.pointer);
        current=identity(uintptr_t(obj->GetOuterPrivate()));
    }
    auto n=describe(oi);
    std::string body="\"event\":\"construction\",\"constructed\":"+id_json(oi)
        +",\"class\":"+id_json(cls)+",\"class_name\":"+policy::quote(n.type)
        +",\"object_name\":"+policy::quote(n.name)+",\"outer\":"+id_json(outer)
        +",\"anchor_world\":"+id_json(world)+",\"outer_chain_matches_anchor_world\":"+(world_matches?"true":"false")
        +",\"outer_chain_hops\":"+std::to_string(hop)
        +",\"is_class_default_object\":"+((read<uint32_t>(oi.pointer+8)&0x10u)?"true":"false")
        +",\"resolved_at_callback_only\":true,\"spawn_success_verified\":false,\"original_primary_proven\":false"
        +",\"scope\":\"observed_unattributed\"";
    if(nesting.epoch==epoch.load()&&!frames.empty())body+=",\"observed_outer_call\":"+std::to_string(frames.back().call);
    emit(body);busy=false;
}
static void construction(H::TCallbackIterationData<U::UObject*>&data,const U::FStaticConstructObjectParameters&p){
    try{construction_impl(data,p);}catch(...){callback_failure();}
}

#include "spawn_probe_impl.hpp"
#include "binding_probe_impl.hpp"
#include "setting_value_probe_impl.hpp"

extern "C" __declspec(dllexport) int trace_init(void*){
    std::lock_guard<std::mutex>g(lock);if(module){status();return 0;}HMODULE pinned{};if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,reinterpret_cast<LPCWSTR>(&trace_init),&pinned))return 0;module=pinned;wchar_t path[32768]{};if(!GetModuleFileNameW(module,path,32768))return 0;folder=path;auto slash=folder.find_last_of(L'\\');if(slash==std::wstring::npos)return 0;folder.resize(slash);FILETIME a{},b{},c{},d{};GetProcessTimes(GetCurrentProcess(),&a,&b,&c,&d);creation=(uint64_t(a.dwHighDateTime)<<32)|a.dwLowDateTime;
    GetModuleFileNameW(nullptr,path,32768);if(!guard::approved_executable(path)){reason="unsupported_executable";status();return 0;}
    auto cache_path=std::wstring(path);cache_path.resize(cache_path.find_last_of(L'\\'));cache_path+=L"\\..\\..\\Content\\Paks\\Pak02.pak";
    char cache_digest[65]{};if(!guard::hash_file(cache_path.c_str(),cache_digest)||std::strcmp(cache_digest,"1bd834d1bd5992e8c65436b21687527a53c3ad2e58aa7651e877a876738978ea")){reason="unsupported_cache";status();return 0;}auto runtime=GetModuleHandleW(L"UE4SS.dll");char digest[65]{};if(!runtime||!GetModuleFileNameW(runtime,path,32768)||!guard::hash_file(path,digest)||std::strcmp(digest,"fe439e413adeb048b38243a0e3ea878459b7f879237e20b56845ea121f5316e5")){reason="unsupported_ue4ss";status();return 0;}
    // No game image, reflection or object-array access before both exact disk gates.
    image=uintptr_t(GetModuleHandleW(nullptr));approved=true;reason="disabled";status();return 0;
}
extern "C" __declspec(dllexport) int trace_control(void*){
    std::lock_guard<std::mutex>g(lock);if(!module)return 0;FILE*f{};if(_wfopen_s(&f,(folder+L"\\trace-request.txt").c_str(),L"rb")){reason="missing_request";status();return 0;}char magic[32]{},action[16]{},token[65]{};unsigned long long m{},w{};int n=std::fscanf(f,"%31s %15s %64s %llx %llx",magic,action,token,&m,&w);std::fclose(f);
    if(n!=5||std::strcmp(magic,"FDPTRACE1")||!policy::token(token)){reason="invalid_request";status();return 0;}nonce=token;
    if(!std::strcmp(action,"stop")){enabled=false;binding_probe::last_sample_nonce.clear();reason="disabled";if(stream){std::fflush(stream);std::fclose(stream);stream=nullptr;}status();return 0;}
    if(!approved){reason="unsupported_process";status();return 0;}
    if(!std::strcmp(action,"start")){
        if(enabled){reason="already_started";status();return 0;}manager=identity(uintptr_t(m));world=identity(uintptr_t(w));if(!manager.pointer||!world.pointer||policy::object_path(full(read<uintptr_t>(manager.pointer+16)))!="/Script/Angelscript.A_ClientHPreviewManager"||policy::object_path(full(read<uintptr_t>(world.pointer+16)))!="/Script/Engine.World"){reason="invalid_anchor";status();return 0;}
        if(stream){std::fclose(stream);stream=nullptr;}budget={};names.clear();ticks.clear();stream=_wfsopen((folder+L"\\trace-events.ndjson").c_str(),L"wb",_SH_DENYWR);if(!stream){reason="log_open_failed";status();return 0;}binding_thread=GetCurrentThreadId();++epoch;
        if(!registered){H::RegisterProcessEventPreCallback(pre,{false,false,L"FDPoseTrace",L"readonly_pre"});H::RegisterProcessEventPostCallback(post,{false,false,L"FDPoseTrace",L"readonly_post"});H::RegisterStaticConstructObjectPostCallback(construction,{false,true,L"FDPoseTrace",L"readonly_construction"});registered=true;}
        binding_probe::last_sample_nonce.clear();spawn_probe::calls=0;spawn_probe::stack_reads=0;
        spawn_probe::initialize();reason="recording";enabled=true;
        emit("\"event\":\"start\",\"diagnostic_version\":\"0.1.7\",\"spawn_observer_ready\":"+std::string(spawn_probe::ready?"true":"false")+",\"spawn_observer_status\":"+policy::quote(spawn_probe::state)+",\"minhook_initialize_code\":"+std::to_string(spawn_probe::initialize_code)+",\"minhook_create_code\":"+std::to_string(spawn_probe::create_code)+",\"minhook_enable_code\":"+std::to_string(spawn_probe::enable_code)+",\"role_replacement_performed\":false,\"binding_thread\":"+std::to_string(binding_thread.load())+",\"anchor_manager\":"+id_json(manager)+",\"anchor_world\":"+id_json(world));
    }else if(!std::strcmp(action,"sample")){if(enabled){
        if(emit("\"event\":\"sample\",\"anchor_manager\":"+id_json(manager)+",\"anchor_world\":"+id_json(world)))binding_probe::last_sample_nonce=nonce;
        else binding_probe::last_sample_nonce.clear();
        std::fflush(stream);
    }else reason="disabled";}else reason="invalid_action";
    if(budget.rows>=policy::Budget::max_rows||budget.bytes>=policy::Budget::max_bytes){enabled=false;reason="log_limit";}status();return 0;
}
