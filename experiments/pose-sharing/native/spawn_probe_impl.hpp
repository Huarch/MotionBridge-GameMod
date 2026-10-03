// Included after the existing trace globals/helpers. No gameplay setters.
#include "spawn_policy.hpp"
#include "source_context_targets.hpp"
#include <MinHook.h>
#include <intrin.h>

namespace spawn_probe {
using Spawn=void*(__fastcall*)(const void*,const void*,const void*,const void*,bool,void*);
using Format=spawn_policy::RawString*(__fastcall*)(spawn_policy::RawString*);
using Free=void(__fastcall*)(void*);
static Spawn original{};
static bool installed{};static std::atomic<bool> ready{false};
static unsigned char patched[32]{};
static const char* state="uninitialized";
static int initialize_code=-999,create_code=-999,enable_code=-999;
static thread_local unsigned depth{};
static uint64_t calls{},stack_reads{};
static constexpr uint64_t max_calls=128;
static bool signatures(bool hooked) {
    for(const auto& spec:kSourceContextSpecs) {
        if(hooked&&spec.rva==0x5313200)continue;
        if(!readable(image+spec.rva,32)||std::memcmp((void*)(image+spec.rva),spec.signature32,32))return false;
    }
    if(!readable(image+0x522b540,sizeof(kSpawnActor_genericFull))
        ||std::memcmp((void*)(image+0x522b540),kSpawnActor_genericFull,sizeof(kSpawnActor_genericFull)))return false;
    if(!readable(image+0x522b2a0,sizeof(kFormatAngelscriptCallstack_genericFull))
        ||std::memcmp((void*)(image+0x522b2a0),kFormatAngelscriptCallstack_genericFull,sizeof(kFormatAngelscriptCallstack_genericFull)))return false;
    return !hooked || (readable(image+0x5313200,32)&&!std::memcmp((void*)(image+0x5313200),patched,32));
}

static std::string pointer_json(uintptr_t p) {char b[40]{};std::sprintf(b,"\"0x%llx\"",(unsigned long long)p);return b;}
struct Stack {std::string status;std::vector<spawn_policy::ScriptFrame> frames;};
static Stack script_stack() {
    Stack result{"unresolved",{}};
    spawn_policy::RawString output{};
    auto* returned=reinterpret_cast<Format>(image+0x521b680)(&output);
    const bool valid=returned==&output && spawn_policy::shape(output)
        && (!output.data || readable(output.data,size_t(output.capacity)*sizeof(wchar_t)));
    if(!valid) {
        // Unknown engine-owned string state: do not free an unproven pointer.
        ready=false;state="stack_string_invalid_quarantined";result.status=state;return result;
    }
    struct Release {uintptr_t p;~Release(){if(p)reinterpret_cast<Free>(image+0x1286170)((void*)p);}} release{output.data};
    ++stack_reads;
    if(output.num>8192){result.status="oversized_stack_text_not_read";return result;}
    if(output.num==0){result.status="empty";return result;}
    const auto* data=reinterpret_cast<const wchar_t*>(output.data);
    if(data[output.num-1]!=0){result.status="nonterminated_stack_text";return result;}
    auto text=utf8(std::wstring(data,size_t(output.num-1)));
    if(text=="No Angelscript Context"){result.status="no_angelscript_context";return result;}
    result.frames=spawn_policy::frames(text);
    result.status=result.frames.empty()?"no_parseable_frames":"named_frames_observed";
    return result;
}
static std::string stack_json(const Stack& stack) {
    auto body="\"script_stack_status\":"+policy::quote(stack.status)+",\"script_frames\":[";
    bool first=true;
    for(const auto& f:stack.frames) {
        if(!first)body+=',';first=false;
        body+="{\"declaration\":"+policy::quote(f.declaration)+",\"line\":"+std::to_string(f.line)+",\"column\":"+std::to_string(f.column)+"}";
    }
    return body+"] ,\"script_frame_order\":\"innermost_first_outermost_last\",\"named_script_context\":"
        +policy::quote(spawn_policy::context_kind(stack.frames))
        +",\"source_loop_proven\":false,\"source_ordinal\":null,\"role_replacement_performed\":false";
}
static void fail() noexcept {
    busy=false;ready=false;state="observer_exception";
}
static void* __fastcall observe(const void* c,const void* l,const void* r,const void* n,bool deferred,void* level) {
    // Always forward exactly once, including unsupported/reentrant calls.
    if(!enabled||!ready||busy||GetCurrentThreadId()!=binding_thread||depth)
        return spawn_policy::forward(original,c,l,r,n,deferred,level);
    struct Depth {Depth(){++depth;}~Depth(){--depth;}} depth_guard;
    auto return_address=uintptr_t(_ReturnAddress());
    uint64_t captured_epoch{},call{};bool written=false;
    try {
        busy=true;std::lock_guard<std::mutex>g(lock);
        if(enabled&&ready&&calls<max_calls && budget.rows+4<policy::Budget::max_rows
            && budget.bytes+32768<policy::Budget::max_bytes
            && (GetTickCount64()/1000!=budget.window||budget.in_window<250)
            && same(manager,identity(manager.pointer))&&same(world,identity(world.pointer))) {
            if(!signatures(true)){ready=false;state="source_signature_changed";}
            const auto cls=ready?identity(read<uintptr_t>(uintptr_t(c))):Identity{};
            auto wc=identity(read<uintptr_t>(image+0xb9af808));
            // The native is an actor spawn interface. No input fields are
            // modified; even invalid class storage still passes to original.
            if(cls.pointer) {
                const auto stack=script_stack();
                captured_epoch=epoch.load();call=++calls;
                std::string body="\"event\":\"native_spawn_pre\",\"spawn_call\":"+std::to_string(call)
                    +",\"requested_class\":"+id_json(cls)+",\"requested_class_name\":"+policy::quote(full(cls.pointer))
                    +",\"as_world_context\":"+id_json(wc)+",\"native_return_address\":"+pointer_json(return_address)
                    +",\"native_return_is_verified_generic_site\":"+(return_address==image+0x522b574?"true":"false")
                    +",\"b_deferred_spawn\":"+(deferred?"true":"false")
                    +",\"parameters_forwarded_unchanged\":true,\"diagnostic_version\":\"0.1.7\","+stack_json(stack);
                if(nesting.epoch==captured_epoch&&!frames.empty()) {
                    body+=",\"observed_outer_call\":"+std::to_string(frames.back().call)
                        +",\"observed_outer_context\":"+id_json(identity(frames.back().c));
                }
                written=emit(body);
            }
        }
        busy=false;
    }catch(...){fail();}
    // Never hold the log mutex or trace busy flag across gameplay execution.
    auto* result=spawn_policy::forward(original,c,l,r,n,deferred,level);
    if(written)try {
        busy=true;std::lock_guard<std::mutex>g(lock);
        if(enabled&&epoch.load()==captured_epoch) {
            auto actor=identity(uintptr_t(result));
            emit("\"event\":\"native_spawn_post\",\"spawn_call\":"+std::to_string(call)
                +",\"returned_actor\":"+id_json(actor)+",\"returned_nonnull\":"+(result?"true":"false")
                +",\"returned_live_object_verified\":"+(actor.pointer?"true":"false")
                +",\"parameters_forwarded_unchanged\":true,\"return_forwarded_unchanged\":true"
                +",\"source_loop_proven\":false,\"source_ordinal\":null,\"role_replacement_performed\":false",true);
        }
        busy=false;
    }catch(...){fail();}
    return result;
}
static bool initialize() {
    ready=false;
    if(installed) {
        ready=signatures(true);
        state=ready?"ready":"observer_hook_changed";return ready;
    }
    if(!signatures(false)){state="source_signature_mismatch";return false;}
    const auto mh=MH_Initialize();initialize_code=int(mh);if(mh!=MH_OK&&mh!=MH_ERROR_ALREADY_INITIALIZED){state="minhook_initialize_failed";return false;}
    auto* target=(void*)(image+0x5313200);
    const auto created=MH_CreateHook(target,(void*)&observe,(void**)&original);create_code=int(created);
    if(created!=MH_OK){state="spawn_hook_create_failed";return false;}
    const auto started=MH_EnableHook(target);enable_code=int(started);
    if(started!=MH_OK){MH_RemoveHook(target);original=nullptr;state="spawn_hook_enable_failed";return false;}
    std::memcpy(patched,target,32);installed=true;ready=true;state="ready";return true;
}
}
