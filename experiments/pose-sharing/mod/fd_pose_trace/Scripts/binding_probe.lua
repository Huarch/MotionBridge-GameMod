-- Passive F7 source candidate observer. This module does not establish operation
-- ownership or a copy/apply ticket; no business function or setter is invoked.
local M={}
local EXE='290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
local avatar_enum={[0]=0,[1]=1,[10]=2,[17]=3,[20]=4,[23]=5,[28]=6,[31]=7,[32]=8,[33]=9}
local function integer(v,lo,hi)return type(v)=='number' and math.type(v)=='integer' and v>=lo and v<=hi end
local function valid(o)local ok,v=pcall(function()return o and o:IsValid()end);return ok and v==true end
local function pointer(o)
    assert(valid(o),'invalid borrowed object');local p=o:GetAddress()
    assert(integer(p,1,0x7fffffffffffffff),'invalid borrowed address');return string.format('0x%x',p)
end
local function optional(o,k)local ok,v=pcall(function()return o[k]end);return ok and v or nil end
local function identity(v)
    return type(v)=='table' and v.valid==true and type(v.pointer)=='string' and v.pointer:match('^0x%x+$')
        and integer(v.index,0,2000000) and integer(v.serial,0,0x7fffffff)
end
local function appearance_identity(v)
    return type(v)=='table' and v.valid==true and integer(v.index,0,2000000) and integer(v.serial,0,0x7fffffff)
end
local function same(a,b)return identity(a) and identity(b) and a.pointer==b.pointer and a.index==b.index and a.serial==b.serial end
local function read(path,cap)
    local f=assert(io.open(path,'rb'),'missing binding response');local s=f:read(cap+1);f:close()
    assert(type(s)=='string' and #s<=cap,'binding response budget');return s
end
local function discard(path)
    local f=io.open(path,'rb');if f then f:close();assert(os.remove(path),'cannot discard previous binding response')end
end
function M.open(directory,log)
    assert(type(directory)=='string' and directory:match('[/\\]$'),'directory must end with separator')
    local json=dofile(directory..'bounded_json.lua') -- Inert; native load occurs only in collect.
    local native
    local sampler={}
    function sampler.collect(nonce,a,binding,live,trace_epoch,anchor)
        local report={schema='fd-pose-actor-binding/v1',nonce=nonce,read_only=true,offline_fixture=false,
            scope='Playtest Desktop',complete_character_setting=false,original_primary_proven=false,
            local_owner_verified=false,role_verified=false,operation_binding_verified=false,
            source_candidate_ready=false,setting_payload_copied=false,engine_ticket_open=false,
            actor_identity_values_read=true,nested_setting_payload_read=false,error='',status='rejected'}
        local ok,why=pcall(function()
            assert(type(nonce)=='string' and #nonce>0 and #nonce<=64 and nonce:match('^[%w_-]+$'),'invalid binding nonce')
            assert(type(a)=='table' and a.schema=='fd-pose-appearance-probe/v1' and a.nonce==nonce and a.exe_sha256==EXE
                and a.error=='' and a.role_read==true and a.customization_read==true and a.read_only==true
                and a.complete_character_setting==false,'appearance gate unavailable')
            assert(integer(a.pid,1,0xffffffff) and integer(a.thread,1,0xffffffff) and appearance_identity(a.world)
                and type(a.process_created)=='string' and #a.process_created<=19 and a.process_created:match('^[1-9]%d*$')
                and avatar_enum[a.role_id]~=nil,'appearance identity unavailable')
            assert(identity(anchor) and anchor.index==a.world.index and anchor.serial==a.world.serial
                and anchor.nonce==nonce and anchor.pid==a.pid and anchor.process_created==a.process_created
                and anchor.thread==a.thread and anchor.trace_epoch==trace_epoch
                and anchor.pointer_basis=='native trace sample anchor_world.pointer','canonical trace anchor mismatch')
            assert(integer(trace_epoch,1,0x7fffffff) and type(live)=='function' and live()==true,'fresh trace epoch unavailable')
            assert(type(binding)=='table' and valid(binding.controller) and valid(binding.world),'live binding unavailable')
            local controller,world=binding.controller,binding.world
            local wp,cp=pointer(world),pointer(controller)
            assert(wp==anchor.pointer and controller:IsLocalPlayerController()==true and pointer(controller:GetWorld())==wp,'local scope changed')
            local pawn=controller.Pawn;local pp=pointer(pawn)
            assert(pointer(pawn:GetWorld())==wp,'pawn outside scope')
            report.pid=a.pid;report.process_created=a.process_created;report.thread=a.thread
            report.world_anchor={pointer=anchor.pointer,index=anchor.index,serial=anchor.serial,pointer_basis=anchor.pointer_basis}
            report.trace_epoch=trace_epoch;report.native_role_id=a.role_id;report.expected_avatar_enum=avatar_enum[a.role_id]
            local objects,order,labels,first,latest={},{},{},{},{}
            report.identities=latest;report.bindings=labels
            local function add(o,label)
                local p=pointer(o)
                if not objects[p]then assert(#order<64,'object batch budget');objects[p]=o;order[#order+1]=p end
                labels[label]=p;return p
            end
            add(controller,'controller');add(world,'world');add(pawn,'pawn')
            local roots={rooms={},previews={}}
            for _,spec in ipairs({{'A_RoomManager','rooms'},{'A_PreviewCharacterManager','previews'}})do
                local all=FindAllOf(spec[1]) or {};local count=0
                for _,o in pairs(all)do
                    count=count+1;assert(count<=16,'class candidate budget')
                    local p=add(o,spec[2]..tostring(count));roots[spec[2]][#roots[spec[2]]+1]=p
                end
            end
            local sequence=0;local batches=0
            local function capture()
                assert(live()==true,'F7 epoch changed');batches=batches+1;assert(batches<=5,'native batch budget')
                if not native then native=assert(package.loadlib(directory..'fd_pose_trace.dll','binding_capture'))end
                local target=directory..'binding-identities.json';discard(target)
                local fields={'FDPB1',nonce,cp:sub(3),wp:sub(3),tostring(#order)}
                for _,p in ipairs(order)do fields[#fields+1]=p:sub(3)end
                local request=table.concat(fields,' ')..'\n';assert(#request<=32768,'request budget')
                local f=assert(io.open(directory..'binding-request.txt','wb'));local wrote,e=f:write(request);local closed,ce=f:close();assert(wrote and closed,e or ce)
                native();local n=json.decode(read(target,131072),131072)
                assert(n.schema=='fd-pose-binding-identities/v1' and n.nonce==nonce and n.pid==a.pid
                    and n.created_decimal==a.process_created and n.thread==a.thread and n.trace_epoch==trace_epoch,
                    'native binding sample epoch/process mismatch')
                assert(n.status=='ready' and n.error=='' and n.read_only==true and n.local_owner_verified==false and n.role_verified==false,
                    'native binding sample rejected or overclaims authority')
                assert(integer(n.sample_sequence,1,0x7fffffffffffffff) and n.sample_sequence>sequence,'native binding sequence stale')
                sequence=n.sample_sequence
                report.native_batches=batches;report.last_native_sequence=sequence
                assert(identity(n.controller) and n.controller.pointer==cp and same(n.world,anchor) and n.world.pointer==wp,'native scope mismatch')
                assert(type(n.records)=='table' and #n.records==#order,'native record count mismatch')
                local seen={}
                for _,r in ipairs(n.records)do
                    assert(identity(r) and objects[r.pointer] and not seen[r.pointer] and r.identity_stable==true,'invalid/duplicate/unstable native object')
                    assert(identity(r.class_identity) and type(r.class_name)=='string' and #r.class_name>0 and #r.class_name<=256
                        and type(r.outer_chain_matches_anchor_world)=='boolean' and type(r.outer_identity)=='table','native class/outer identity missing')
                    if first[r.pointer]then
                        local old=first[r.pointer]
                        assert(same(old,r) and same(old.class_identity,r.class_identity) and old.class_name==r.class_name
                            and old.outer_chain_matches_anchor_world==r.outer_chain_matches_anchor_world,'identity recycled between reads')
                        assert(old.outer_identity.valid==r.outer_identity.valid and old.outer_identity.pointer==r.outer_identity.pointer
                            and old.outer_identity.index==r.outer_identity.index and old.outer_identity.serial==r.outer_identity.serial,'outer changed between reads')
                    else first[r.pointer]=r end
                    latest[r.pointer]=r;seen[r.pointer]=true
                end
                for _,p in ipairs(order)do assert(seen[p],'native omitted requested object')end
                assert(same(n.controller,latest[cp]) and same(n.world,latest[wp]),'native top-level/batch scope identity differs')
                assert(live()==true,'F7 epoch changed after identities')
            end
            local function inworld(p)
                local r=latest[p];return r and r.outer_chain_matches_anchor_world==true and pointer(objects[p]:GetWorld())==wp
            end
            capture() -- Identity proof before dereferencing discovered actor properties.
            local rooms,previews={},{}
            for _,p in ipairs(roots.rooms)do if inworld(p)then
                local o=objects[p];local avatar,mode=optional(o,'PlayerAvatar'),optional(o,'pawnModeManager')
                if valid(avatar) and valid(mode)then rooms[#rooms+1]={room=p,avatar=add(avatar,'room_avatar_'..p),mode=add(mode,'room_mode_'..p),room_mode=optional(o,'CurPawnMode')}end
            end end
            for _,p in ipairs(roots.previews)do if inworld(p)then
                local o=objects[p];local c=optional(o,'Character');local q={manager=p,selected_role=optional(o,'SelectedRoleID'),using_role=optional(o,'UsingRoleID')}
                if valid(c)then q.character=add(c,'preview_character_'..p)end;previews[#previews+1]=q
            end end
            capture()
            local selected
            for _,r in ipairs(rooms)do
                if inworld(r.mode) and inworld(r.avatar)then
                    local m=objects[r.mode];local avatar=optional(m,'AvatarPawn');local female=optional(m,'Character');local free=optional(m,'FreeCamPawn')
                    if valid(avatar)then r.mode_avatar=add(avatar,'mode_avatar_'..r.mode)end
                    if valid(female)then r.female=add(female,'mode_character_'..r.mode)end
                    if valid(free)then r.free_camera=add(free,'mode_free_'..r.mode)end
                    if r.avatar==pp and r.mode_avatar==pp then assert(not selected,'multiple current avatar room relationships');selected=r end
                end
            end
            capture()
            report.room_candidates=rooms;report.preview_candidates=previews
            assert(selected,'no unique local Pawn/PlayerAvatar/AvatarPawn relationship (FreeCam is observational only)')
            assert(integer(selected.room_mode,0,5) and selected.room_mode~=3,'room transition or unknown mode')
            -- CurrentRole is intentionally not compared: its integer domain is not proved.
            local avatar=objects[pp];local current_role=optional(avatar,'CurrentRole');local preview_state=optional(avatar,'PreviewState')
            assert(integer(current_role,-0x80000000,0x7fffffff) and integer(preview_state,-0x80000000,0x7fffffff),'avatar scalar summary unavailable')
            report.avatar_current_role=current_role;report.avatar_current_role_semantics='unknown';report.avatar_preview_state=preview_state
            local component=optional(avatar,'AC_Suit');assert(valid(component),'existing avatar AC_Suit unavailable')
            local component_pointer=add(component,'current_avatar_suit')
            if selected.female then
                assert(inworld(selected.female),'female display outside current world')
                -- CachedSuitCom is a script-private candidate, not a guaranteed USMAP field.
                local cached=optional(objects[selected.female],'CachedSuitCom')
                if valid(cached)then selected.cached_suit=add(cached,'female_cached_suit')end
            end
            capture()
            local c=latest[component_pointer]
            assert(inworld(component_pointer) and identity(c.outer_identity) and c.outer_identity.pointer==pp
                and same(c.outer_identity,latest[pp]),'component is not an existing direct subobject of the local avatar')
            local character=optional(component,'Character');local suit=optional(component,'CurrentSuitID')
            assert(integer(character,0,33) and character==a.role_id,'component E_EnumCharacter differs from native current role')
            assert(integer(suit,-0x80000000,0x7fffffff),'suit ID summary unavailable')
            local colors=component.CurrentSuitColorCustomData;local color_count=colors:GetArrayNum()
            assert(integer(color_count,0,256),'colors count exceeds passive budget')
            local flags={}
            for _,k in ipairs({'ApplyColorToAll','ApplyGlossinessToAll','CustomClothColor'})do
                local v=component[k];assert(type(v)=='boolean','component flag unavailable: '..k);flags[k]=v
            end
            report.setting_source={object_pointer=component_pointer,source_kind='existing_avatar_AC_Suit',character_enum=character,
                current_suit_id=suit,colors_count=color_count,flags=flags,nested_payload_read=false,
                fields={{target='CustomData',source='Data',type='F_DataFemale'},{target='SuitState',source='DataDressState',type='F_DataDressState'},
                    {target='SuitId',source='CurrentSuitID',type='int32'},{target='DIYState',source='DIYState',type='F_DIYState'},
                    {target='Colors',source='CurrentSuitColorCustomData',type='TArray<F_ApparelPartsCustomData>'},
                    {target='ApplyColorToAll',source='ApplyColorToAll',type='bool'},{target='ApplyGlossinessToAll',source='ApplyGlossinessToAll',type='bool'},
                    {target='CustomClothColor',source='CustomClothColor',type='bool'}},role_id_source='native appearance current-role getter'}
            assert(pointer(controller.Pawn)==pp and pointer(objects[selected.room].PlayerAvatar)==pp
                and pointer(objects[selected.room].pawnModeManager)==selected.mode and pointer(objects[selected.mode].AvatarPawn)==pp
                and pointer(avatar.AC_Suit)==component_pointer and component.Character==character and component.CurrentSuitID==suit
                and colors:GetArrayNum()==color_count and avatar.CurrentRole==current_role and avatar.PreviewState==preview_state
                and objects[selected.room].CurPawnMode==selected.room_mode,'borrowed relationship/scalar changed')
            for k,v in pairs(flags)do assert(component[k]==v,'component flag changed')end
            -- Fifth native batch brackets all scalar/header reads and catches object recycling.
            capture();report.native_batches=batches;report.last_native_sequence=sequence
            report.identities=latest;report.bindings=labels
            report.status='candidate';report.source_candidate_ready=true
            report.remaining_proof='CurrentRole integer semantics and original-primary selection remain unproved; no copy/apply authorization'
        end)
        if not ok then report.error=tostring(why):sub(1,1024);report.status='rejected';report.source_candidate_ready=false end
        return report
    end
    return sampler
end
return M
