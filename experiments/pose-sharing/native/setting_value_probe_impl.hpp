// Host-owned values only. Never constructs, copies or destroys an engine setting.
#include "host_type_plan.hpp"
#include "host_value_policy.hpp"
#include "host_read_guard.hpp"
#include <unordered_set>
#include <iomanip>
#include <locale>
#include <Unreal/Property/FEnumProperty.hpp>
namespace setting_values {
namespace P=fd::pose_snapshot_plan;
struct Pair {const char* target;const char* source;};
static constexpr Pair source_pairs[]={{"CustomData","Data"},{"SuitState","DataDressState"},{"SuitId","CurrentSuitID"},{"DIYState","DIYState"},{"Colors","CurrentSuitColorCustomData"},{"ApplyColorToAll","ApplyColorToAll"},{"ApplyGlossinessToAll","ApplyGlossinessToAll"},{"CustomClothColor","CustomClothColor"}};
struct Span {uintptr_t pointer;std::vector<unsigned char> bytes;};
struct Reader {
 size_t nodes{},elements{},bytes{};std::vector<Span> spans;host_read_guard::EncodedBudget encoded;
 std::string leaf(std::string text){encoded.add(text.size());return text;}
 void append(std::string& out,const std::string& text){host_values::require(text.size()<=host_read_guard::EncodedBudget::limit-out.size(),"intermediate setting JSON budget");out+=text;}
 void literal(std::string& out,const std::string& text){encoded.add(text.size());append(out,text);}
 void save(uintptr_t p,size_t size) {
  host_values::require(size<=4*1024*1024-bytes&&readable(p,size),"unreadable setting range or byte budget");bytes+=size;
  Span value{p,std::vector<unsigned char>(size)};std::memcpy(value.bytes.data(),(void*)p,size);spans.push_back(std::move(value));
 }
 template<class T>T scalar(uintptr_t p){save(p,sizeof(T));T v{};std::memcpy(&v,spans.back().bytes.data(),sizeof(T));return v;}
 bool unchanged()const {for(const auto& s:spans)if(!readable(s.pointer,s.bytes.size())||std::memcmp((void*)s.pointer,s.bytes.data(),s.bytes.size()))return false;return true;}
 static std::string name(U::UObject* object){host_values::require(object&&identity(uintptr_t(object)).pointer,"invalid reflected type");return utf8(object->GetName());}
 static std::string kind(U::FProperty* p){host_values::require(p&&readable(uintptr_t(p),32),"invalid property metadata");return utf8(p->GetClass().GetFName().ToString());}
 template<class T>static T* cast(U::FProperty* p){auto* value=U::CastField<T>(p);host_values::require(value!=nullptr,"reflected property cast failed");return value;}
 static bool ancestry(U::UStruct* type,const char* path,U::UStruct* exact=nullptr){
  std::unordered_set<uintptr_t> seen;bool found=false;
  for(auto* at=type;at;at=at->GetSuperStruct()){
   host_values::require(seen.size()<32&&identity(uintptr_t(at)).pointer&&seen.insert(uintptr_t(at)).second,"class ancestry invalid");
   auto canonical=full(uintptr_t(at));auto separator=canonical.find(' ');if(separator!=std::string::npos)canonical=canonical.substr(separator+1);
   if((path&&canonical==path)||(exact&&same(identity(uintptr_t(at)),identity(uintptr_t(exact)))))found=true;
  }return found;
 }
 static size_t alignment(U::FProperty* p){
  const auto k=kind(p);const auto w=width(p);size_t a{};
  if(k=="StructProperty"){auto* type=cast<U::FStructProperty>(p)->GetStruct().Get();host_values::require(type&&identity(uintptr_t(type)).pointer&&type->GetStructureSize()>0&&w==size_t(type->GetStructureSize()),"structure stride invalid");a=size_t(type->GetMinAlignment());}
  else if(k=="BoolProperty"||k=="ByteProperty"||k=="EnumProperty")a=1;
  else if(k=="IntProperty"||k=="FloatProperty"){host_values::require(w==4,"primitive stride invalid");a=4;}
  else if(k=="DoubleProperty"){host_values::require(w==8,"double stride invalid");a=8;}
  else if(k=="StrProperty"||k=="ArrayProperty"){host_values::require(w==16,"dynamic header stride invalid");a=8;}
  else throw std::runtime_error("unsupported array inner alignment");
  host_values::require(a&&a<=4096&&!(a&(a-1))&&w%a==0,"metadata alignment/stride invalid");return a;
 }
 static std::vector<U::FProperty*> declared(U::UStruct* type) {
  host_values::require(type&&identity(uintptr_t(type)).pointer,"invalid metadata type");std::vector<U::FProperty*> result;
  std::unordered_set<uintptr_t> seen;
  for(auto* at=type->GetChildProperties();at;at=U::GetNextField(at)) {
   host_values::require(seen.size()<512&&readable(uintptr_t(at),32)&&seen.insert(uintptr_t(at)).second,"property chain invalid/cycle/budget");
   auto* p=U::CastField<U::FProperty>(at);host_values::require(p!=nullptr,"nonproperty in setting declaration");result.push_back(p);
  }return result;
 }
 static U::FProperty* find(U::UStruct* type,const char* key) {
  std::unordered_set<uintptr_t> seen;U::FProperty* found{};
  for(auto* at=type;at;at=at->GetSuperStruct()) {
   host_values::require(seen.size()<32&&seen.insert(uintptr_t(at)).second&&identity(uintptr_t(at)).pointer,"type ancestry invalid");
   for(auto* p:declared(at))if(utf8(p->GetName())==key){host_values::require(!found,"duplicate required field");found=p;}
  }host_values::require(found,"required source field unavailable");return found;
 }
 static size_t width(U::FProperty* p) {
  host_values::require(p&&p->GetArrayDim()==1&&p->GetElementSize()>0&&p->GetElementSize()<=65536,"invalid reflected field width");return size_t(p->GetElementSize());
 }
 std::string number(double value){host_values::finite(value);if(value==0&&std::signbit(value))return "-0.0";std::ostringstream s;s.imbue(std::locale::classic());s<<std::setprecision(17)<<value;return s.str();}
 std::string value(U::FProperty* p,uintptr_t address,const P::Field& expected,unsigned depth) {
  host_values::require(++nodes<=20000&&depth<=12,"setting node/depth budget");const auto actual=kind(p);const auto size=width(p);
  host_values::require(actual==expected.kind||(std::string(expected.kind)=="EnumProperty"&&actual=="ByteProperty"),"setting property kind changed");
  host_values::require(readable(address,size),"setting field inaccessible");
  if(actual=="StructProperty") {
   U::UScriptStruct* type=cast<U::FStructProperty>(p)->GetStruct();host_values::require(name(type)==expected.nested&&size==size_t(type->GetStructureSize()),"setting structure identity/size changed");
   return structure(type,address,expected.nested,depth+1);
  }
  if(actual=="ArrayProperty") {
   host_values::require(size==16,"TArray header size changed");auto* inner=cast<U::FArrayProperty>(p)->GetInner();const auto stride=width(inner);
   auto h=scalar<host_values::Header>(address);host_values::require(host_values::shape(h,256)&&elements+size_t(h.num)<=4096,"array header/budget invalid");elements+=size_t(h.num);
   const auto align=alignment(inner);host_values::require(!h.data||h.data%align==0,"array data alignment invalid");
   const auto payload=host_values::product(size_t(h.num),stride);if(payload)save(h.data,payload);
   P::Field item=expected;item.kind=expected.inner_kind;item.inner_kind="";
   // Validate the inner type even for an empty array; soft leaf values remain unreachable.
   const auto inner_kind=kind(inner);host_values::require(inner_kind==item.kind||(std::string(item.kind)=="EnumProperty"&&inner_kind=="ByteProperty"),"array inner kind changed");
   if(inner_kind=="StructProperty")host_values::require(name(cast<U::FStructProperty>(inner)->GetStruct())==item.nested,"array inner structure changed");
   if(inner_kind=="EnumProperty"||inner_kind=="ByteProperty")validate_enum(inner,item);
   std::string result;literal(result,"[");for(int32_t i=0;i<h.num;++i){if(i)literal(result,",");append(result,value(inner,h.data+size_t(i)*stride,item,depth+1));}literal(result,"]");return result;
  }
  if(actual=="BoolProperty") {
   auto* b=cast<U::FBoolProperty>(p);auto offset=b->GetByteOffset();host_values::require(offset<size,"bool byte offset outside field");
   return leaf(host_values::boolean(scalar<uint8_t>(address+offset),b->GetFieldMask(),b->GetByteMask())?"true":"false");
  }
  if(actual=="StrProperty") {
   host_values::require(size==16,"FString header size changed");auto h=scalar<host_values::Header>(address);host_values::require(host_values::shape(h,4096),"FString header invalid");
   host_values::require(!h.data||h.data%2==0,"FString alignment invalid");if(!h.num)return leaf("\"\"");save(h.data,size_t(h.num)*2);std::wstring text(size_t(h.num),0);std::memcpy(text.data(),spans.back().bytes.data(),size_t(h.num)*2);
   host_values::require(text.back()==0,"FString missing terminal null");text.pop_back();int count=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text.data(),int(text.size()),nullptr,0,nullptr,nullptr);
   host_values::require((text.empty()||count>0)&&count<=8192,"invalid or oversized UTF16 setting string");std::string out(size_t(count),0);
   if(count)host_values::require(WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,text.data(),int(text.size()),out.data(),count,nullptr,nullptr)==count,"UTF16 conversion failed");return leaf(policy::quote(out));
  }
  if(actual=="DoubleProperty"){host_values::require(size==8,"double width changed");return leaf(number(scalar<double>(address)));}
  if(actual=="FloatProperty"){host_values::require(size==4,"float width changed");return leaf(number(scalar<float>(address)));}
  if(actual=="IntProperty"){host_values::require(size==4,"int width changed");return leaf(std::to_string(scalar<int32_t>(address)));}
  if(actual=="EnumProperty"||actual=="ByteProperty") {
   validate_enum(p,expected);return leaf(std::to_string(scalar<uint8_t>(address)));
  }
  throw std::runtime_error("reachable unsupported setting leaf (including SoftObjectProperty)");
 }
 static void validate_enum(U::FProperty* p,const P::Field& expected){
  U::UEnum* enumeration{};const auto actual=kind(p);
  if(actual=="EnumProperty"){auto* e=cast<U::FEnumProperty>(p);enumeration=e->GetEnum();auto* underlying=e->GetUnderlyingProperty();host_values::require(underlying&&kind(underlying)=="ByteProperty"&&width(underlying)==1,"enum underlying kind/width/dimension changed");}
  else {host_values::require(actual=="ByteProperty","enum kind changed");enumeration=cast<U::FByteProperty>(p)->GetEnum();}
  host_values::require(width(p)==1&&enumeration&&name(enumeration)==expected.enum_name,"enum identity/width changed");
 }
 std::string structure(U::UStruct* type,uintptr_t address,const char* owner,unsigned depth) {
  host_values::require(name(type)==owner&&!type->GetSuperStruct(),"unexpected setting structure ancestry");const auto extent=type->GetStructureSize();host_values::require(extent>0&&extent<=65536,"structure extent invalid");
  auto properties=declared(type);size_t expected_count{};for(const auto& f:P::fields)if(std::string(f.owner)==owner)++expected_count;
  host_values::require(expected_count&&properties.size()==expected_count,"setting structure declaration incomplete/extra fields");std::string result;literal(result,"{");bool first=true;
  for(const auto& f:P::fields)if(std::string(f.owner)==owner) {
   U::FProperty* found{};for(auto* p:properties)if(utf8(p->GetName())==f.name){host_values::require(!found,"duplicate setting member");found=p;}
   host_values::require(found&&found->GetOffset_Internal()>=0,"setting member missing/offset invalid");auto offset=host_values::extent(size_t(found->GetOffset_Internal()),width(found),size_t(extent));
   if(!first)literal(result,",");first=false;literal(result,policy::quote(f.name)+":");append(result,value(found,address+offset,f,depth+1));
  }literal(result,"}");return result;
 }
 std::string setting(uintptr_t component,int32_t role) {
  auto id=identity(component);auto* type=reinterpret_cast<U::UStruct*>(read<uintptr_t>(component+16));host_values::require(id.pointer&&identity(uintptr_t(type)).pointer,"setting source invalid");
  host_values::require(ancestry(type,"/Script/Angelscript.U_AC_Suit"),"source is not a verified suit component subclass");int32_t source_bytes=type->GetStructureSize();host_values::require(source_bytes>0&&source_bytes<=1024*1024,"component typed size invalid");
  std::string output;literal(output,"{\"RoleId\":"+std::to_string(role));
  for(const auto& pair:source_pairs) {
   auto* p=find(type,pair.source);host_values::require(p->GetOffset_Internal()>=0,"source field offset invalid");auto off=host_values::extent(size_t(p->GetOffset_Internal()),width(p),size_t(source_bytes));
   const P::Field* shape{};for(const auto& f:P::fields)if(std::string(f.owner)=="F_CharacterSetting"&&std::string(f.name)==pair.target)shape=&f;
   host_values::require(shape,"unknown source mapping");literal(output,","+policy::quote(pair.target)+":");append(output,value(p,component+off,*shape,0));
  }literal(output,"}");return output;
 }
};
static bool role_supported(int32_t role){for(int32_t allowed:{0,1,10,17,20,23,28,31,32,33})if(role==allowed)return true;return false;}
static std::string identity_set(uintptr_t pc,uintptr_t w,uintptr_t pawn,uintptr_t suit) {return "{\"controller\":"+binding_probe::object_record(pc)+",\"world\":"+binding_probe::object_record(w)+",\"pawn\":"+binding_probe::object_record(pawn)+",\"component\":"+binding_probe::object_record(suit)+"}";}
static bool quarantined=false; // Protected by the existing capture mutex; process lifetime.
struct ReadWork {
 uintptr_t pc{},w{},pawn{},suit{};int32_t role{},wanted_sequence{};uint64_t session{};std::string token;
 Identity controller{},anchor{},avatar{},component{};
 std::string values="null",failure,before_ids="{}",after_ids="{}";bool complete=false;size_t nodes{},elements{},raw_bytes{};
 void execute(){
  try {
 controller=identity(pc);anchor=identity(w);avatar=identity(pawn);component=identity(suit);
 host_values::require(controller.pointer&&avatar.pointer&&component.pointer&&same(anchor,world)&&same(manager,identity(manager.pointer))&&binding_probe::local_controller_class(controller),"source controller/world identity gate failed");

  before_ids=identity_set(pc,w,pawn,suit);
  auto* source=reinterpret_cast<U::UObject*>(suit);
  host_values::require(same(identity(uintptr_t(source->GetOuterPrivate())),avatar),"suit is not existing direct avatar subobject");
  auto* avatar_type=reinterpret_cast<U::UStruct*>(read<uintptr_t>(pawn+16));auto* controller_type=reinterpret_cast<U::UStruct*>(read<uintptr_t>(pc+16));
  auto* pc_pawn=Reader::find(controller_type,"Pawn");auto* avatar_suit=Reader::find(avatar_type,"AC_Suit");
  host_values::require(Reader::ancestry(avatar_type,"/Script/Angelscript.A_AvatarPawn"),"source pawn class changed");
  auto read_object=[&](U::FProperty* p,uintptr_t owner,const char* expected_base){
   host_values::require(Reader::kind(p)=="ObjectProperty"&&Reader::width(p)==8&&p->GetOffset_Internal()>=0,"owner relation property changed");
   auto* type=reinterpret_cast<U::UStruct*>(read<uintptr_t>(owner+16));host_values::require(identity(uintptr_t(type)).pointer&&type->GetStructureSize()>0&&type->GetStructureSize()<=1024*1024,"owner typed extent invalid");
   host_values::extent(size_t(p->GetOffset_Internal()),8,size_t(type->GetStructureSize()));
   auto* property_class=Reader::cast<U::FObjectProperty>(p)->GetPropertyClass().Get();
   host_values::require(property_class&&Reader::ancestry(property_class,expected_base),"owner property class changed");
   const auto object=read<uintptr_t>(owner+size_t(p->GetOffset_Internal()));host_values::require(identity(object).pointer,"owner relation value invalid");
   auto* actual_class=reinterpret_cast<U::UStruct*>(read<uintptr_t>(object+16));
   host_values::require(Reader::ancestry(actual_class,nullptr,property_class),"owner relation value incompatible with property class");return object;
  };
  host_values::require(read_object(pc_pawn,pc,"/Script/Engine.Pawn")==pawn&&read_object(avatar_suit,pawn,"/Script/Angelscript.U_AC_Suit")==suit,"live controller/avatar/suit relation changed");
  auto* source_type=reinterpret_cast<U::UStruct*>(read<uintptr_t>(suit+16));auto* character=Reader::find(source_type,"Character");
  host_values::require(character->GetOffset_Internal()>=0,"character offset invalid");auto character_offset=host_values::extent(size_t(character->GetOffset_Internal()),Reader::width(character),size_t(source_type->GetStructureSize()));
  const P::Field character_shape{"U_AC_Suit","Character","EnumProperty","","ByteProperty","E_EnumCharacter"};
  Reader before;host_values::require(before.value(character,suit+character_offset,character_shape,0)==std::to_string(role),"suit role differs from fresh native getter argument");
  auto first=before.setting(suit,role);Reader after;
  host_values::require(after.value(character,suit+character_offset,character_shape,0)==std::to_string(role),"suit role changed");auto second=after.setting(suit,role);
  host_values::require(first==second&&before.unchanged()&&after.unchanged(),"setting values or borrowed dynamic storage changed");
  host_values::require(read_object(pc_pawn,pc,"/Script/Engine.Pawn")==pawn&&read_object(avatar_suit,pawn,"/Script/Angelscript.U_AC_Suit")==suit&&same(identity(uintptr_t(source->GetOuterPrivate())),avatar),"source relation changed after read");
  host_values::require(same(controller,identity(pc))&&same(anchor,identity(w))&&same(avatar,identity(pawn))&&same(component,identity(suit))&&session==epoch.load()&&enabled&&nonce==token&&binding_probe::sequence==uint64_t(wanted_sequence),"source identity/epoch changed");
  after_ids=identity_set(pc,w,pawn,suit);host_values::require(before_ids==after_ids,"source class/outer identities changed");
  nodes=before.nodes;elements=before.elements;raw_bytes=before.bytes;values=std::move(first);complete=true;


  }catch(const std::exception& e){failure=e.what();}catch(...){failure="native setting reader exception";}
 }
};
static void read_phase(void* opaque){static_cast<ReadWork*>(opaque)->execute();}
static void capture() {
 if(!approved||!enabled||busy||GetCurrentThreadId()!=binding_thread)return;
 std::lock_guard<std::mutex>g(lock);const auto target=folder+L"\\setting-value-snapshot.json",temporary=target+L".tmp";
 DeleteFileW(target.c_str());DeleteFileW(temporary.c_str());
 if(!approved||!enabled||busy||GetCurrentThreadId()!=binding_thread)return;
 FILE* f{};if(_wfopen_s(&f,(folder+L"\\setting-value-request.txt").c_str(),L"rb"))return;
 char bytes[2049]{};auto length=std::fread(bytes,1,sizeof(bytes),f);auto error=std::ferror(f);std::fclose(f);if(error||length>=sizeof(bytes))return;
 std::istringstream input(std::string(bytes,length));std::string magic,token,pc_text,w_text,pawn_text,suit_text,role_text,sequence_text,trailing;
 if(!(input>>magic>>token>>pc_text>>w_text>>pawn_text>>suit_text>>role_text>>sequence_text)||magic!="FDPVALUE1"||!policy::token(token)||token!=nonce||token!=binding_probe::last_sample_nonce||input>>trailing)return;
 uintptr_t pc{},w{},pawn{},suit{};int32_t role{},wanted_sequence{};
 if(!binding_probe::hex(pc_text,pc)||!binding_probe::hex(w_text,w)||!binding_probe::hex(pawn_text,pawn)||!binding_probe::hex(suit_text,suit)
  ||!spawn_policy::decimal(role_text,role)||!role_supported(role)||!spawn_policy::decimal(sequence_text,wanted_sequence)||wanted_sequence<=0||uint64_t(wanted_sequence)!=binding_probe::sequence)return;
 const auto session=epoch.load();ReadWork work;work.pc=pc;work.w=w;work.pawn=pawn;work.suit=suit;work.role=role;work.wanted_sequence=wanted_sequence;work.session=session;work.token=token;
 struct Busy {Busy(){busy=true;}~Busy(){busy=false;}} busy_guard;
 if(quarantined)work.failure="setting reader quarantined after hardware fault";
 else if(!host_read_guard::run(read_phase,&work)){quarantined=true;work.complete=false;work.values="null";work.before_ids="{}";work.after_ids="{}";work.failure="borrowed setting access fault; snapshot reader quarantined";}
 const auto& controller=work.controller;const auto& anchor=work.anchor;const auto& avatar=work.avatar;const auto& component=work.component;
 const auto& values=work.values;const auto& failure=work.failure;const auto& before_ids=work.before_ids;const auto& after_ids=work.after_ids;
 const auto complete=work.complete;const auto nodes=work.nodes,elements=work.elements,raw_bytes=work.raw_bytes;
 const auto response="{\"schema\":\"fd-pose-setting-value-snapshot/v1\",\"nonce\":"+policy::quote(token)+",\"pid\":"+std::to_string(GetCurrentProcessId())+",\"created_decimal\":"+policy::quote(std::to_string(creation))
  +",\"thread\":"+std::to_string(GetCurrentThreadId())+",\"trace_epoch\":"+std::to_string(session)+",\"last_native_sequence\":"+std::to_string(wanted_sequence)+",\"status\":"+policy::quote(complete?"ready":"rejected")+",\"error\":"+policy::quote(failure)
  +",\"host_value_snapshot_complete\":"+(complete?"true":"false")+",\"read_only\":true,\"complete_character_setting\":false,\"engine_lifecycle_abi_verified\":false,\"engine_binding_ticket_open\":false,\"engine_setting_constructed\":false,\"setting_applied\":false,\"runtime_replacement_verified\":false"
  +",\"role_id\":"+std::to_string(role)+",\"role_basis\":\"fresh correlated appearance argument equals component Character\",\"controller\":"+binding_probe::qualified(controller)+",\"world\":"+binding_probe::qualified(anchor)+",\"pawn\":"+binding_probe::qualified(avatar)+",\"component\":"+binding_probe::qualified(component)
  +",\"identities_before\":"+before_ids+",\"identities_after\":"+after_ids+",\"nodes\":"+std::to_string(nodes)+",\"array_elements\":"+std::to_string(elements)+",\"bytes_observed\":"+std::to_string(raw_bytes)+",\"full_projection_reads\":"+(complete?"2":"0")+",\"raw_spans_unchanged\":"+(complete?"true":"false")+",\"values\":"+values+"}\n";
 if(response.size()>512*1024)return;
 if(_wfopen_s(&f,temporary.c_str(),L"wb"))return;const auto wrote=std::fwrite(response.data(),1,response.size(),f);const auto closed=std::fclose(f);
 if(wrote!=response.size()||closed||!MoveFileExW(temporary.c_str(),target.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)){DeleteFileW(temporary.c_str());DeleteFileW(target.c_str());}
}
}
extern "C" __declspec(dllexport) int setting_value_capture(void*) {try{setting_values::capture();}catch(...){DeleteFileW((folder+L"\\setting-value-snapshot.json").c_str());}return 0;}
