-- Read-only complete host-value snapshot validation, F7 gate only.
-- The native file owns values as JSON primitives; no engine setting is created.
local M={}
local EXE='290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
local ROLES={[0]=true,[1]=true,[10]=true,[17]=true,[20]=true,[23]=true,[28]=true,[31]=true,[32]=true,[33]=true}
local function int(v,lo,hi)return type(v)=='number' and math.type(v)=='integer' and v>=lo and v<=hi end
local function valid(o)local ok,v=pcall(function()return o and o:IsValid()end);return ok and v==true end
local function address(o)
 assert(valid(o),'invalid source reference');local p=o:GetAddress();assert(int(p,1,0x7fffffffffffffff),'invalid source pointer');return string.format('0x%x',p)
end
local function id(v)return type(v)=='table' and v.valid==true and type(v.pointer)=='string' and v.pointer:match('^0x%x+$') and int(v.index,0,2000000) and int(v.serial,0,0x7fffffff)end
local function equal(a,b)return id(a) and id(b) and a.pointer==b.pointer and a.index==b.index and a.serial==b.serial end
local function read(path)
 local f=assert(io.open(path,'rb'),'native value file missing');local raw=f:read(524289);f:close()
 assert(type(raw)=='string' and #raw<=524288,'native value JSON byte budget');return raw
end
function M.open(directory,log)
 assert(type(directory)=='string' and directory:match('[/\\]$'),'directory separator required')
 local json=dofile(directory..'value_json.lua');local schema=dofile(directory..'value_schema.lua');local sha=dofile(directory..'value_sha256.lua')
 local capture
 local function values(v,shape,budget,depth)
  budget.nodes=budget.nodes+1;assert(budget.nodes<=20000 and depth<=12,'host value structure budget')
  local kind=shape.kind
  if kind=='StructProperty'then
   assert(type(v)=='table' and (getmetatable(v)or{}).__json_kind=='object','host struct JSON shape')
   local fields=assert(schema[shape.struct],'unknown canonical struct').fields;local keys={}
   for _,p in ipairs(fields)do assert(v[p.name]~=nil,'missing canonical field '..p.name);keys[p.name]=true;values(v[p.name],p,budget,depth+1)end
   for k in pairs(v)do assert(keys[k],'extra canonical struct field')end
  elseif kind=='ArrayProperty'then
   assert(type(v)=='table' and (getmetatable(v)or{}).__json_kind=='array' and #v<=256,'host array JSON shape/count')
   budget.elements=budget.elements+#v;assert(budget.elements<=4096,'host array aggregate budget')
   for _,item in ipairs(v)do values(item,shape.inner,budget,depth+1)end
  elseif kind=='IntProperty'then assert(int(v,-0x80000000,0x7fffffff),'host int32')
  elseif kind=='EnumProperty'then assert(shape.inner.kind=='ByteProperty' and int(v,0,255),'host byte enum')
  elseif kind=='BoolProperty'then assert(type(v)=='boolean','host boolean')
  elseif kind=='DoubleProperty' or kind=='FloatProperty'then
   assert(type(v)=='number' and v==v and v>-math.huge and v<math.huge,'host finite float')
   if kind=='FloatProperty'then assert(math.abs(v)<=3.4028234663852886e38 and string.unpack('<f',string.pack('<f',v))==v,'host float32 exact value')end
  elseif kind=='StrProperty'then
   assert(type(v)=='string' and #v<=8192 and utf8.len(v),'host string Unicode/byte budget')
   local units=0;for _,code in utf8.codes(v)do units=units+(code>0xffff and 2 or 1)end;assert(units<=4096,'host UTF16 unit budget')
  else error('reachable unsupported canonical value type '..kind)end
 end
 local sampler={}
 function sampler.collect(nonce,a,binding,live,epoch,anchor,source)
  local report={schema='fd-pose-setting-values-validation/v1',nonce=nonce,status='rejected',error='',read_only=true,
   host_value_snapshot_complete=false,complete_character_setting=false,engine_owned_setting_verified=false,
   engine_lifecycle_abi_verified=false,engine_binding_ticket_open=false,setting_applied=false,
   engine_setting_constructed=false,runtime_replacement_verified=false,
   original_primary_proven=false,operation_binding_verified=false,native_output='',native_output_sha256=''}
  local ok,why=pcall(function()
   assert(type(nonce)=='string' and #nonce>0 and #nonce<=64 and nonce:match('^[%w_-]+$'),'invalid value nonce')
   assert(type(a)=='table' and a.schema=='fd-pose-appearance-probe/v1' and a.nonce==nonce and a.exe_sha256==EXE
    and a.error=='' and a.role_read==true and a.customization_read==true and a.read_only==true
    and a.complete_character_setting==false and ROLES[a.role_id],'native appearance required')
   assert(int(a.pid,1,0xffffffff) and int(a.thread,1,0xffffffff) and type(a.process_created)=='string'
    and #a.process_created<=19 and a.process_created:match('^[1-9]%d*$'),'native appearance frame missing')
   assert(id(anchor) and anchor.nonce==nonce and anchor.pid==a.pid and anchor.process_created==a.process_created
    and anchor.thread==a.thread and anchor.trace_epoch==epoch and int(epoch,1,0x7fffffff)
    and anchor.pointer_basis=='native trace sample anchor_world.pointer'
    and a.world.valid==true and anchor.index==a.world.index and anchor.serial==a.world.serial,'canonical native anchor mismatch')
   assert(type(source)=='table' and source.schema=='fd-pose-actor-binding/v1' and source.status=='candidate'
    and source.source_candidate_ready==true and source.read_only==true and source.engine_ticket_open==false
    and source.nonce==nonce and source.pid==a.pid and source.thread==a.thread and source.process_created==a.process_created
    and source.trace_epoch==epoch and source.native_role_id==a.role_id and source.native_batches==5
    and int(source.last_native_sequence,1,0x7fffffffffffffff),'fresh existing source report required')
   assert(type(live)=='function' and live()==true,'fresh F7 native gate required')
   local controller,world=binding.controller,binding.world;local pawn=controller.Pawn;local component=pawn.AC_Suit
   local pointers={controller=address(controller),world=address(world),pawn=address(pawn),component=address(component)}
   assert(controller:IsLocalPlayerController()==true and address(controller:GetWorld())==pointers.world
    and address(pawn:GetWorld())==pointers.world and pointers.world==anchor.pointer,'live owner/world changed')
   assert(pointers.controller==source.bindings.controller and pointers.pawn==source.bindings.pawn
    and pointers.component==source.setting_source.object_pointer and source.setting_source.character_enum==a.role_id,'live source refs changed')
   local expected={};for k,p in pairs(pointers)do expected[k]=assert(source.identities[p],'source identity missing');assert(id(expected[k]),'source identity invalid')end
   assert(equal(expected.world,anchor) and expected.controller.index==a.context.index and expected.controller.serial==a.context.serial
    and a.context.valid==true and equal(expected.component.outer_identity,expected.pawn),'source context/direct outer changed')
   local path=directory..'setting-value-snapshot.json';local old=io.open(path,'rb');if old then old:close();assert(os.remove(path),'cannot discard previous value artifact')end
   if not capture then capture=assert(package.loadlib(directory..'fd_pose_trace.dll','setting_value_capture'))end
   local request=table.concat({'FDPVALUE1',nonce,pointers.controller:sub(3),pointers.world:sub(3),pointers.pawn:sub(3),pointers.component:sub(3),tostring(a.role_id),tostring(source.last_native_sequence)},' ')..'\n'
   assert(#request<=2048,'native value request budget');local f=assert(io.open(directory..'setting-value-request.txt','wb'))
   local wrote,e=f:write(request);local closed,ce=f:close();assert(wrote and closed,e or ce)
   capture();local raw=read(path);local n=json.decode(raw,524288)
   report.native_output='setting-value-snapshot.json';report.native_output_sha256=sha.digest(raw)
   assert(n.schema=='fd-pose-setting-value-snapshot/v1' and n.nonce==nonce and n.pid==a.pid and n.created_decimal==a.process_created
    and n.thread==a.thread and n.trace_epoch==epoch and n.last_native_sequence==source.last_native_sequence and n.role_id==a.role_id,'native value frame/role mismatch')
   assert(int(n.pid,1,0xffffffff) and int(n.thread,1,0xffffffff) and int(n.trace_epoch,1,0x7fffffff)
    and int(n.last_native_sequence,1,0x7fffffffffffffff) and int(n.role_id,0,33),'native frame integer types')
   assert(n.status=='ready' and n.error=='' and n.read_only==true and n.host_value_snapshot_complete==true
    and n.complete_character_setting==false and n.engine_lifecycle_abi_verified==false and n.engine_binding_ticket_open==false
    and n.setting_applied==false and n.engine_setting_constructed==false and n.runtime_replacement_verified==false
    and int(n.full_projection_reads,2,2) and n.raw_spans_unchanged==true,'native complete host snapshot rejected')
   for _,records in ipairs({n.identities_before,n.identities_after})do
    assert(type(records)=='table' and (getmetatable(records)or{}).__json_kind=='object','native source identity set missing')
    local count=0;for k in pairs(records)do assert(expected[k],'unexpected native source identity');count=count+1 end;assert(count==4,'native source identity set incomplete')
    for k,wanted in pairs(expected)do local r=records[k]
     assert(equal(r,wanted) and r.identity_stable==true and equal(r.class_identity,wanted.class_identity)
      and r.class_name==wanted.class_name and r.outer_chain_matches_anchor_world==wanted.outer_chain_matches_anchor_world,'native identity/class/world changed')
     assert(r.outer_identity.valid==wanted.outer_identity.valid and r.outer_identity.pointer==wanted.outer_identity.pointer
      and r.outer_identity.index==wanted.outer_identity.index and r.outer_identity.serial==wanted.outer_identity.serial,'native outer changed')
    end
   end
   assert(n.values.RoleId==a.role_id,'canonical RoleId must use independent native getter')
   local budget={nodes=0,elements=0};values(n.values,{kind='StructProperty',struct='F_CharacterSetting'},budget,0)
   assert(live()==true and address(controller.Pawn)==pointers.pawn and address(pawn.AC_Suit)==pointers.component
    and address(controller:GetWorld())==pointers.world and read(path)==raw,'fresh value gate/file changed')
   report.status='ready';report.host_value_snapshot_complete=true;report.pid=a.pid;report.process_created=a.process_created
   report.thread=a.thread;report.trace_epoch=epoch;report.role_id=a.role_id;report.last_native_sequence=n.last_native_sequence
   report.world={pointer=anchor.pointer,index=anchor.index,serial=anchor.serial};report.value_field_count=9
   report.canonical_value_nodes=budget.nodes;report.array_elements=budget.elements;report.full_projection_reads=2;report.raw_spans_unchanged=true
  end)
  if not ok then report.error=tostring(why):sub(1,1024)end
  return report -- Values remain in their independently archived native JSON file.
 end
 return sampler
end
return M
