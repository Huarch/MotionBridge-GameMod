#include "selection_observation_json.hpp"
namespace binding_probe {
static uint64_t sequence{};
static std::string last_sample_nonce;
static bool hex(const std::string& text,uintptr_t& value) {
    if(text.empty()||text.size()>16)return false;value=0;
    for(unsigned char c:text){unsigned v=c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:c>='A'&&c<='F'?c-'A'+10:16;if(v==16)return false;value=(value<<4)|v;}
    return value!=0;
}
static std::string qualified(Identity value) {
    auto plain=id_json(value);return "{\"valid\":"+std::string(value.pointer?"true":"false")+","+plain.substr(1);
}
static bool local_controller_class(Identity value) {
    auto cls=identity(read<uintptr_t>(value.pointer+16));
    for(unsigned n=0;n<32&&cls.pointer;++n) {
        if(policy::object_path(full(cls.pointer))=="/Script/Engine.PlayerController")return true;
        cls=identity(uintptr_t(reinterpret_cast<U::UStruct*>(cls.pointer)->GetSuperStruct()));
    }
    return false;
}
static std::string object_record(uintptr_t requested) {
    auto before=identity(requested);auto cls=identity(read<uintptr_t>(before.pointer+16));
    Identity outer{};bool matches=false;std::string class_name;
    if(before.pointer) {
        class_name=full(cls.pointer);
        auto* object=reinterpret_cast<U::UObject*>(before.pointer);
        outer=identity(uintptr_t(object->GetOuterPrivate()));auto cursor=outer;
        for(unsigned hop=0;hop<32&&cursor.pointer;++hop) {
            if(same(cursor,world)){matches=true;break;}
            cursor=identity(uintptr_t(reinterpret_cast<U::UObject*>(cursor.pointer)->GetOuterPrivate()));
        }
    }
    auto after=identity(requested);
    return "{\"pointer\":"+spawn_probe::pointer_json(requested)+",\"valid\":"+(before.pointer?"true":"false")
        +",\"index\":"+std::to_string(before.index)+",\"serial\":"+std::to_string(before.serial)
        +",\"class_identity\":"+qualified(cls)+",\"class_name\":"+policy::quote(class_name)
        +",\"outer_identity\":"+qualified(outer)+",\"outer_chain_matches_anchor_world\":"+(matches?"true":"false")
        +",\"identity_stable\":"+(same(before,after)?"true":"false")+"}";
}
static std::string selection_observation_json() {
    const auto s=formal_selection_journal.snapshot(epoch.load());
    const auto current=identity(s.context.pointer);
    return formal_selection_json::serialize(s,{current.pointer,current.index,current.serial},epoch.load());
}
static void capture() {
    std::lock_guard<std::mutex>g(lock);
    auto target=folder+L"\\binding-identities.json",temporary=target+L".tmp";
    DeleteFileW(target.c_str());DeleteFileW(temporary.c_str());
    if(!approved||!enabled||GetCurrentThreadId()!=binding_thread||busy)return;
    FILE* file{};if(_wfopen_s(&file,(folder+L"\\binding-request.txt").c_str(),L"rb"))return;
    char buffer[32769]{};auto size=std::fread(buffer,1,sizeof(buffer),file);auto error=std::ferror(file);std::fclose(file);
    if(error||size>=sizeof(buffer))return;
    std::istringstream input(std::string(buffer,size));std::string magic,token,pc_text,world_text,count_text,trailing;
    if(!(input>>magic>>token>>pc_text>>world_text>>count_text)||magic!="FDPB1"||!policy::token(token)
        ||token!=nonce||token!=last_sample_nonce)return;
    uintptr_t pc{},w{};int32_t count{};
    if(!hex(pc_text,pc)||!hex(world_text,w)||!spawn_policy::decimal(count_text,count)||count<1||count>128)return;
    auto controller=identity(pc);auto anchor=identity(w);
    if(!controller.pointer||!same(anchor,world)||!same(manager,identity(manager.pointer))
        ||!local_controller_class(controller))return;
    std::vector<uintptr_t> pointers;
    for(int32_t n=0;n<count;++n){std::string text;uintptr_t p{};if(!(input>>text)||!hex(text,p))return;pointers.push_back(p);}
    if(input>>trailing)return;
    std::vector<Identity> before;for(auto p:pointers)before.push_back(identity(p));
    std::string rows;for(auto p:pointers){if(!rows.empty())rows+=',';rows+=object_record(p);}
    bool stable=same(controller,identity(pc))&&same(anchor,identity(w));
    for(size_t i=0;i<pointers.size();++i){auto after=identity(pointers[i]);if(before[i].pointer&&!same(before[i],after))stable=false;}
    auto json="{\"schema\":\"fd-pose-binding-identities/v1\",\"status\":"+policy::quote(stable?"ready":"rejected")
        +",\"error\":"+policy::quote(stable?"":"batch_identity_changed")
        +",\"pid\":"+std::to_string(GetCurrentProcessId())+",\"created_decimal\":"+policy::quote(std::to_string(creation))
        +",\"thread\":"+std::to_string(GetCurrentThreadId())+",\"nonce\":"+policy::quote(token)
        +",\"trace_epoch\":"+std::to_string(epoch.load())+",\"sample_sequence\":"+std::to_string(++sequence)
        +",\"read_only\":true,\"local_owner_verified\":false,\"role_verified\":false"
        +",\"selection_observation\":"+selection_observation_json()
        +",\"controller\":"+qualified(controller)+",\"world\":"+qualified(anchor)+",\"records\":["+rows+"]}\n";
    if(json.size()>131072)return;
    if(_wfopen_s(&file,temporary.c_str(),L"wb"))return;
    auto wrote=std::fwrite(json.data(),1,json.size(),file);auto closed=std::fclose(file);
    if(wrote!=json.size()||closed||!MoveFileExW(temporary.c_str(),target.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)) {
        DeleteFileW(temporary.c_str());DeleteFileW(target.c_str());
    }
}
}
extern "C" __declspec(dllexport) int binding_capture(void*) {
    try {binding_probe::capture();}catch(...) {DeleteFileW((folder+L"\\binding-identities.json").c_str());}
    return 0;
}
