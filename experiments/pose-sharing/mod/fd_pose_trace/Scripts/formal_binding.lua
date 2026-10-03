-- Inert, same-F7 reflected formal scene observer. No setters or engine copy ticket.
local M={}
local EXE='290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
local function int(v,lo,hi)return type(v)=='number' and math.type(v)=='integer' and v>=lo and v<=hi end
local function valid(o)local ok,v=pcall(function()return o and o:IsValid()end);return ok and v==true end
local function ptr(o)assert(valid(o),'invalid borrowed object');local p=o:GetAddress();assert(int(p,1,0x7fffffffffffffff),'invalid address');return string.format('0x%x',p)end
local function id(r)return type(r)=='table' and r.valid==true and type(r.pointer)=='string' and r.pointer:match('^0x%x+$') and int(r.index,0,2000000) and int(r.serial,0,0x7fffffff)end
local function same(a,b)return id(a) and id(b) and a.pointer==b.pointer and a.index==b.index and a.serial==b.serial end
local function read(path,cap)local f=assert(io.open(path,'rb'),'native response missing');local s=f:read(cap+1);f:close();assert(type(s)=='string' and #s<=cap,'native response over budget');return s end
local function erase(path)local f=io.open(path,'rb');if f then f:close();assert(os.remove(path),'cannot discard stale response')end end
local function metadata(o)
    local result,seen,levels,visited={},{},0,0;local cls=o:GetClass()
    while valid(cls)do
        levels=levels+1;assert(levels<=32,'inheritance budget');local declaring=cls:GetFullName()
        assert(type(declaring)=='string' and #declaring<=512 and not seen[declaring],'invalid/cyclic declaring type');seen[declaring]=true
        cls:ForEachProperty(function(p)
            visited=visited+1;assert(visited<=2048,'property budget')
            local name=p:GetFName():ToString();assert(type(name)=='string' and #name<=256,'property name budget')
            local row={name=name,kind=p:GetClass():GetFName():ToString(),offset=p:GetOffset_Internal(),declaring_type=declaring}
            assert(int(row.offset,0,1048576),'invalid property offset')
            if row.kind=='ArrayProperty'then row.inner=p:GetInner():GetClass():GetFName():ToString()end
            if result[name]then result[name].ambiguous=true else result[name]=row end
        end)
        cls=cls:GetSuperStruct()
    end
    return result,seen
end
local function field(meta,names,kind,offset,inner)
    local found
    for _,name in ipairs(names)do if meta[name]then assert(not found,'ambiguous accepted names');found=meta[name]end end
    assert(found and not found.ambiguous and found.kind==kind,'missing or wrong reflected kind: '..names[1])
    assert(not offset or found.offset==offset,'reflected offset mismatch: '..found.name)
    assert(not inner or found.inner==inner,'array inner kind mismatch');return found.name,found
end
function M.open(directory)
    assert(type(directory)=='string' and directory:match('[/\\]$'),'directory must end in separator')
    local json=dofile(directory..'bounded_json.lua');local native
    return {collect=function(nonce,a,binding,live,epoch,anchor)
        local report={schema='fd-pose-formal-binding/v1',nonce=nonce,read_only=true,status='rejected',error='',
            local_owner_verified=false,formal_generation_bound=false,original_primary_proven=false,
            source_ordinal_read=false,source_mapping_conditional=false,replacement_performed=false,engine_ticket_open=false}
        local ok,why=pcall(function()
            assert(type(nonce)=='string' and #nonce<=64 and nonce:match('^[%w_-]+$'),'nonce invalid')
            assert(type(a)=='table' and a.schema=='fd-pose-appearance-probe/v1' and a.exe_sha256==EXE and a.nonce==nonce and a.error=='' and a.role_read==true and a.customization_read==true and a.read_only==true,'appearance gate')
            assert(int(a.pid,1,0xffffffff) and int(a.thread,1,0xffffffff) and type(a.process_created)=='string' and #a.process_created<=19 and a.process_created:match('^[1-9]%d*$'),'appearance process gate')
            assert(type(live)=='function' and live()==true and int(epoch,1,0x7fffffff),'live epoch gate')
            assert(id(anchor) and anchor.nonce==nonce and anchor.pid==a.pid and anchor.process_created==a.process_created and anchor.thread==a.thread and anchor.trace_epoch==epoch,'canonical anchor gate')
            local controller,world=binding.controller,binding.world;local cp,wp=ptr(controller),ptr(world)
            assert(wp==anchor.pointer and controller:IsLocalPlayerController()==true and ptr(controller:GetWorld())==wp,'local controller/world changed')
            report.pid=a.pid;report.process_created=a.process_created;report.thread=a.thread;report.trace_epoch=epoch;report.world_anchor=anchor
            local objects,order,first,latest={},{},{},{};local seq,batches=0,0;local selection_fingerprint
            local function add(o)local p=ptr(o);if not objects[p]then assert(#order<64,'object budget');objects[p]=o;order[#order+1]=p end;return p end
            add(controller);add(world)
            local function capture()
                assert(live()==true,'F7 invalidated');batches=batches+1;assert(batches<=6,'batch budget')
                native=native or assert(package.loadlib(directory..'fd_pose_trace.dll','binding_capture'))
                local target=directory..'binding-identities.json';erase(target)
                local words={'FDPB1',nonce,cp:sub(3),wp:sub(3),tostring(#order)};for _,p in ipairs(order)do words[#words+1]=p:sub(3)end
                local f=assert(io.open(directory..'binding-request.txt','wb'));assert(f:write(table.concat(words,' ')..'\n'));assert(f:close());native()
                local n=json.decode(read(target,131072),131072)
                assert(n.schema=='fd-pose-binding-identities/v1' and n.status=='ready' and n.error=='' and n.read_only==true and n.local_owner_verified==false and n.role_verified==false,'native identity rejected')
                assert(n.nonce==nonce and n.pid==a.pid and n.created_decimal==a.process_created and n.thread==a.thread and n.trace_epoch==epoch,'native identity epoch/process mismatch')
                assert(int(n.sample_sequence,1,0x7fffffffffffffff) and n.sample_sequence>seq,'stale native identity sequence');seq=n.sample_sequence
                assert(n.controller.pointer==cp and same(n.world,anchor) and #n.records==#order,'native batch scope/count mismatch')
                local seen={}
                for _,r in ipairs(n.records)do
                    assert(id(r) and objects[r.pointer] and not seen[r.pointer] and r.identity_stable==true and id(r.class_identity),'invalid/duplicate native identity')
                    assert(type(r.class_name)=='string' and #r.class_name<=512 and type(r.outer_chain_matches_anchor_world)=='boolean','class/world metadata missing')
                    if first[r.pointer]then local old=first[r.pointer];assert(same(old,r) and same(old.class_identity,r.class_identity) and old.class_name==r.class_name and old.outer_chain_matches_anchor_world==r.outer_chain_matches_anchor_world,'identity/class/world changed')end
                    first[r.pointer]=first[r.pointer] or r;latest[r.pointer]=r;seen[r.pointer]=true
                end
                for _,p in ipairs(order)do assert(seen[p],'omitted native identity')end
                assert(same(n.controller,latest[cp]),'controller top-level identity mismatch')
                local selection=n.selection_observation or {schema='fd-pose-selection-observation/v1',status='notavailable',observed=false}
                assert(selection.schema=='fd-pose-selection-observation/v1' and type(selection.observed)=='boolean','selection observation schema')
                if selection.observed then
                    assert(selection.status=='observed' and selection.trace_epoch==epoch and int(selection.generation,1,0x7fffffffffffffff) and int(selection.selection_call,1,0x7fffffffffffffff) and id(selection.context),'selection observation identity/generation')
                    assert(type(selection.card_valid)=='boolean' and (not selection.card_valid or int(selection.card_id,0,0x7fffffff)) and selection.local_owner_verified==false and selection.formal_generation_bound==false,'selection observation overclaims/layout')
                else assert(selection.status=='notavailable','selection unavailable status')end
                local fingerprint=json.encode(selection)
                if selection_fingerprint then assert(selection_fingerprint==fingerprint,'selection changed within F7')else selection_fingerprint=fingerprint end
                report.selection_observation=selection;report.identities=latest;report.native_batches=batches;report.last_native_sequence=seq
                assert(live()==true,'F7 invalidated after native identities')
            end
            local function inworld(p)assert(latest[p] and latest[p].outer_chain_matches_anchor_world==true and ptr(objects[p]:GetWorld())==wp,'object outside verified world')end
            local function meta(o,path)local m,anc=metadata(o);assert(anc[path],'class ancestry mismatch: '..path);return m end
            capture();inworld(cp)
            local cm=meta(controller,'ASClass /Script/Angelscript.A_RoomManager')
            local cn=field(cm,{'ClientHManager'},'ObjectProperty');local pn=field(cm,{'HPerformer'},'ObjectProperty')
            local client=controller[cn];local performer=controller[pn]
            if not valid(client) or not valid(performer)then report.status='notavailable';report.reason='no_existing_formal_relationship';return end
            local hp,hp0=add(client),add(performer);capture();inworld(hp);inworld(hp0)
            local hm=meta(client,'ASClass /Script/Angelscript.A_ClientHManager')
            local rn=field(hm,{'Room'},'ObjectProperty');local hn=field(hm,{'hManager'},'ObjectProperty')
            assert(ptr(client[rn])==cp,'client Room differs from local controller')
            local hc=client[hn];local hcp=add(hc);capture();inworld(hcp)
            local hcm=meta(hc,'ASClass /Script/Angelscript.A_ClientHController')
            local my=field(hcm,{'MyHPerformer'},'ObjectProperty',1920);local room=field(hcm,{'RoomxManager'},'ObjectProperty',1928)
            if not valid(hc[my])then report.status='notavailable';report.reason='no_current_my_performer';return end
            assert(ptr(hc[my])==hp0 and ptr(hc[room])==cp,'formal/controller relationship differs')
            local fm=meta(performer,'ASClass /Script/Angelscript.A_HPerformer')
            local card=field(fm,{'CardId','CardID'},'IntProperty',2344)
            local anim=field(fm,{'AnimID','AnimId'},'IntProperty',712)
            local player=field(fm,{'PlayerId','PlayerID'},'StrProperty',2184)
            local ismy=field(fm,{'IsMyHPerformer'},'BoolProperty',2329)
            local owner=field(fm,{'Owner'},'ObjectProperty',344)
            local list=field(fm,{'AnimInstanceList'},'ArrayProperty',1912,'ObjectProperty')
            local cardid=performer[card];assert(int(cardid,-1,0x7fffffff),'CardId invalid')
            local animid=performer[anim];assert(int(animid,-1,0x7fffffff),'AnimID invalid')
            local playerstring=performer[player];if type(playerstring)~='string'then playerstring=playerstring:ToString()end
            assert(type(playerstring)=='string' and #playerstring<=256 and not playerstring:find('\0',1,true),'PlayerId string invalid')
            local myvalue=performer[ismy];assert(type(myvalue)=='boolean','IsMyHPerformer invalid')
            local po=performer[owner];local ownerp=valid(po) and add(po) or nil
            local array=performer[list];local num=array:GetArrayNum();assert(int(num,0,16),'formal actor list budget')
            local actors={};array:ForEach(function(i,param)
                assert(int(i,1,num) and not actors[i],'array index invalid');local actor=param:get();actors[i]=add(actor)
            end)
            assert(#actors==num,'array changed while reading');capture()
            report.reflected_property_contract={card=fm[card],animation=fm[anim],player=fm[player],is_my=fm[ismy],owner=fm[owner],actors=fm[list],my_performer=hcm[my],room_relation=hcm[room]}
            local result={identity=latest[hp0],card_id=cardid,anim_id=animid,player_id_present=#playerstring>0,player_id_length=#playerstring,player_id_within_f7_stable=false,is_my_h_performer=myvalue,owner_identity=ownerp and latest[ownerp] or nil,
                owner_matches_controller=ownerp==cp,actor_count=num,actors={},relationships={controller=latest[cp],client_manager=latest[hp],h_controller=latest[hcp]}}
            local source={['ASClass /Script/Angelscript.A_CharacterGala']={ordinal=0,role=31},['ASClass /Script/Angelscript.A_CharacterTchoTcho']={ordinal=1,role=21}}
            local covered,actor_reads={},{};local conditional=cardid==482 and animid==553 and num==2 and myvalue==true and ownerp==cp
            for i,p in ipairs(actors)do
                inworld(p);local actor=objects[p];local am=meta(actor,'ASClass /Script/Angelscript.A_BaseAnimCharacter')
                local an=field(am,{'Owner'},'ObjectProperty',344);local role=field(am,{'Character'},'EnumProperty',1040)
                local ao=actor[an];local ap=valid(ao) and ptr(ao) or nil;local roleid=actor[role];assert(int(roleid,0,33),'character enum invalid')
                actor_reads[i]={actor=actor,owner_name=an,role_name=role,owner_pointer=ap,role_id=roleid}
                local spec=source[latest[p].class_name];local matches=cardid==482 and animid==553 and spec and roleid==spec.role and ap==hp0 and not covered[spec.ordinal]
                if matches then covered[spec.ordinal]=p else conditional=false end
                result.actors[i]={identity=latest[p],success_list_index=i-1,owner_matches_performer=ap==hp0,role_id=roleid,
                    source_ordinal_candidate=matches and spec.ordinal or nil,mapping_basis='Card482 exact unique original class and enum; never list order'}
            end
            conditional=conditional and covered[0]~=nil and covered[1]~=nil
            assert(ptr(controller[cn])==hp and ptr(controller[pn])==hp0 and ptr(client[rn])==cp and ptr(client[hn])==hcp and ptr(hc[my])==hp0 and ptr(hc[room])==cp,'formal graph changed')
            assert(performer[card]==cardid and performer[anim]==animid and performer[ismy]==myvalue and array:GetArrayNum()==num,'formal scalars/list changed')
            local playeragain=performer[player];if type(playeragain)~='string'then playeragain=playeragain:ToString()end
            assert(playeragain==playerstring and ((valid(performer[owner]) and ptr(performer[owner])) or nil)==ownerp,'formal player/owner changed')
            local again={};array:ForEach(function(i,param)again[i]=ptr(param:get())end);for i,p in ipairs(actors)do assert(again[i]==p,'actor list identity changed')end
            for _,v in ipairs(actor_reads)do local own=v.actor[v.owner_name];assert(v.actor[v.role_name]==v.role_id and ((valid(own) and ptr(own)) or nil)==v.owner_pointer,'actor owner/role changed')end
            capture()
            assert(ptr(controller[cn])==hp and ptr(controller[pn])==hp0 and ptr(client[rn])==cp and ptr(client[hn])==hcp and ptr(hc[my])==hp0 and ptr(hc[room])==cp,'formal graph changed after final native batch')
            assert(performer[card]==cardid and performer[anim]==animid and performer[ismy]==myvalue and array:GetArrayNum()==num,'formal scalar/header changed after final native batch')
            local finalplayer=performer[player];if type(finalplayer)~='string'then finalplayer=finalplayer:ToString()end
            assert(finalplayer==playerstring and ((valid(performer[owner]) and ptr(performer[owner])) or nil)==ownerp,'formal player/owner changed after final native batch')
            local finalactors={};array:ForEach(function(i,param)finalactors[i]=ptr(param:get())end);for i,p in ipairs(actors)do assert(finalactors[i]==p,'actor list changed after final native batch')end
            for _,v in ipairs(actor_reads)do local own=v.actor[v.owner_name];assert(v.actor[v.role_name]==v.role_id and ((valid(own) and ptr(own)) or nil)==v.owner_pointer,'actor owner/role changed after final native batch')end
            result.player_id_within_f7_stable=true
            report.formal=result;report.status=cardid==-1 and 'notavailable' or 'observed'
            report.reason=cardid==-1 and 'performer_not_playing_card' or 'formal_values_observed_generation_unbound'
            report.source_mapping_conditional=conditional;report.source_mapping_card_limit=482
            report.formal_graph_matches_local_controller=true
            -- Equal CardId and a same-card reselection do not prove an asynchronous generation.
            local s=report.selection_observation
            report.selection_context_matches_client=id(s.context) and same(s.context,latest[hp]) or false
            report.selection_card_matches_formal=s.card_valid==true and s.card_id==cardid
            report.remaining_proof='Formal asynchronous generation attribution remains unproved; owner/PlayerId are observations, not an apply ticket.'
        end)
        if not ok then report.status='rejected';report.error=tostring(why):sub(1,1024);report.source_mapping_conditional=false end
        return report
    end}
end
return M
