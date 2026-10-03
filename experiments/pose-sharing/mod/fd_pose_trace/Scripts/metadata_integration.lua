-- F7-only integration. Loading registers a callback; it reads no game state.
-- Authority comes from existing native appearance + trace artifacts, not a bool.
local M={}
local EXE='290760a7b8c57d4a841fb3484f3159aec8f3164cb9a797e185c60f851b51f57d'
local roles={[0]='Alet',[1]='Erika',[10]='Anya',[17]='Celia',[20]='Elizabeth',
             [23]='Juzi',[28]='Talon',[31]='Galatea',[32]='YanShi',[33]='ADA'}
local function int(v,low,high)
    return type(v)=='number' and math.type(v)=='integer' and v>=low and v<=high
end
local function valid(o)local ok,v=pcall(function()return o and o:IsValid()end);return ok and v==true end
local function address(o)
    assert(valid(o),'live object unavailable');local v=o:GetAddress()
    assert(int(v,1,0x7fffffffffffffff),'invalid live pointer');return string.format('0x%x',v)
end
local function read(path,cap)
    local f=assert(io.open(path,'rb'),'diagnostic file unavailable: '..path)
    local data=f:read(cap+1);f:close();assert(type(data)=='string' and #data<=cap,'diagnostic byte budget exceeded');return data
end
local function remove(path)
    local f=io.open(path,'rb');if f then f:close();assert(os.remove(path),'cannot discard old metadata artifact')end
end
local function identity(item)
    return type(item)=='table' and item.valid==true and int(item.index,0,2000000) and int(item.serial,0,0x7fffffff)
end
function M.open(directory,log)
    assert(type(directory)=='string' and directory:match('[/\\]$'),'module directory must end with separator')
    local json=dofile(directory..'bounded_json.lua')
    local setting=dofile(directory..'setting_metadata.lua')
    local spawn=dofile(directory..'spawn_metadata.lua')
    local actor_binding=dofile(directory..'binding_probe.lua').open(directory,log)
    local setting_values=dofile(directory..'setting_values.lua').open(directory,log)
    local formal_binding=dofile(directory..'formal_binding.lua').open(directory)
    local function gate(nonce,raw,binding)
        assert(type(nonce)=='string' and #nonce>0 and #nonce<=64 and nonce:match('^[%w_-]+$'),'invalid nonce')
        assert(type(raw)=='string' and #raw<=32768,'appearance response byte budget exceeded')
        assert(read(directory..'appearance-snapshot.json',32768)==raw,'appearance artifact changed')
        local a=json.decode(raw,32768)
        assert(type(a)=='table' and a.schema=='fd-pose-appearance-probe/v1' and a.nonce==nonce,'wrong appearance schema/nonce')
        assert(a.exe_sha256==EXE and a.error=='' and a.role_read==true and a.customization_read==true,
               'native appearance getter not ready for supported build')
        assert(a.read_only==true and a.complete_character_setting==false,'invalid native appearance scope')
        assert(int(a.pid,1,0xffffffff) and int(a.thread,1,0xffffffff),'invalid native process/thread')
        assert(type(a.process_created)=='string' and a.process_created:match('^[1-9]%d*$') and #a.process_created<=19,'invalid native creation token')
        assert(identity(a.context) and identity(a.world) and identity(a.proxy),'native live object identities unavailable')
        assert(int(a.role_id,0,33) and roles[a.role_id] and a.canonical_role_name==roles[a.role_id] and type(a.name_matches_canonical)=='boolean' and type(a.role_name)=='string' and #a.role_name>0 and #a.role_name<=128,'invalid current role diagnostics')
        local strides={8,2,20,8}
        assert(type(a.customization_arrays)=='table' and #a.customization_arrays==4,'native customization output incomplete')
        for i,v in ipairs(a.customization_arrays)do
            assert(type(v)=='table' and int(v.part,0,3) and v.part==i-1 and int(v.stride,1,20) and v.stride==strides[i] and int(v.count,0,64), 'invalid customization output header')
            assert(type(v.hex)=='string' and #v.hex==v.count*v.stride*2 and not v.hex:find('[^0-9a-f]'),'invalid customization output shape')
        end
        local trace=read(directory..'trace-events.ndjson',16*1024*1024)
        local found,count=nil,0
        for line in trace:gmatch('[^\r\n]+')do
            if line:find('"event":"sample"',1,true) and line:find('"nonce":"'..nonce..'"',1,true)then
                assert(#line<=8192,'trace sample row oversized');local sample=json.decode(line,8192)
                if sample.event=='sample' and sample.nonce==nonce then found=sample;count=count+1 end
            end
        end
        assert(count==1 and found.schema=='fd-pose-trace/v1','trace sample nonce must be unique')
        assert(int(found.session,1,0x7fffffff),'invalid trace epoch')
        assert(int(found.created,1,0x7fffffffffffffff) and tostring(found.created)==a.process_created,'trace/appearance creation mismatch or integer precision loss')
        assert(int(found.pid,1,0xffffffff) and int(found.thread,1,0xffffffff) and found.pid==a.pid and found.thread==a.thread,'trace/appearance process or thread mismatch')
        local w=found.anchor_world
        assert(type(w)=='table' and int(w.index,0,2000000) and int(w.serial,0,0x7fffffff) and w.index==a.world.index and w.serial==a.world.serial and type(w.pointer)=='string' and w.pointer:match('^0x%x+$'),'trace/appearance world mismatch')
        assert(type(binding)=='table' and valid(binding.controller) and valid(binding.world),'missing live Lua binding')
        local controller,world=binding.controller,binding.world
        local controller_pointer,world_pointer=address(controller),address(world)
        assert(world_pointer==w.pointer,'trace/Lua world pointer mismatch')
        assert(controller:IsLocalPlayerController()==true,'local ownership predicate changed')
        assert(address(controller:GetWorld())==world_pointer,'controller live world changed')
        local pawn=controller.Pawn;assert(valid(pawn) and address(pawn:GetWorld())==world_pointer,'local pawn live world mismatch')
        local pawn_pointer=address(pawn)
        local function status()
            local line=read(directory..'trace-status.txt',1024)
            local pid,created,active,_,_,reason,token=line:match('^FDPTRACE1 (%d+) (%x+) ([01]) (%d+) (%d+) ([%w_]+) ([%w_-]+)%s*$')
            assert(pid and tonumber(pid)==a.pid and active=='1' and reason=='recording' and token==nonce,'trace native status is stale or inactive')
            local stamp=tonumber(created,16)
            assert(int(stamp,1,0x7fffffffffffffff) and tostring(stamp)==a.process_created,'trace native status process mismatch')
        end
        local function live()
            status()
            assert(controller:IsLocalPlayerController()==true,'local ownership predicate changed')
            assert(address(controller)==controller_pointer and address(world)==world_pointer,'live Lua binding changed')
            assert(address(controller:GetWorld())==world_pointer and address(controller.Pawn)==pawn_pointer and address(controller.Pawn:GetWorld())==world_pointer,'live pawn/world binding changed')
            assert(read(directory..'appearance-snapshot.json',32768)==raw,'native appearance artifact changed')
            return true
        end
        live()
        -- Getter identities intentionally contain no pointer. Preserve raw a;
        -- the pointer comes only from this same correlated native trace sample.
        local canonical_anchor={valid=true,pointer=w.pointer,index=w.index,serial=w.serial,
            nonce=nonce,pid=a.pid,process_created=a.process_created,thread=a.thread,trace_epoch=found.session,
            pointer_basis='native trace sample anchor_world.pointer'}
        return a,w,controller_pointer,pawn_pointer,live,found.session,canonical_anchor
    end
    _G.FD_POSE_METADATA_SAMPLE=function(nonce,raw,binding)
        local target=directory..'metadata-snapshot.json';local temporary=target..'.tmp'
        local okay,error=pcall(function()
            remove(target);remove(temporary)
            local a,w,controller_pointer,pawn_pointer,live,trace_epoch,canonical_anchor=gate(nonce,raw,binding)
            local report={schema='fd-pose-metadata-snapshot/v1',nonce=nonce,pid=a.pid,
                process_created=a.process_created,thread=a.thread,exe_sha256=EXE,
                native_appearance_verified=true,native_trace_sample_verified=true,
                read_only=true,complete_character_setting=false,original_primary_proven=false,
                world={pointer=w.pointer,index=w.index,serial=w.serial},error='',
                scope='Playtest Desktop diagnostic; VR unverified',runtime_replacement_verified=false,
                native_gate_basis='fresh existing native appearance response plus trace sample/status; same nonce/process/thread/world',
                independent_native_hash_check=false,metadata_actor_index_serial_verified=false,
                no_additional_nested_setting_payload_read=false,limited_setting_scalar_summary_read=true,
                host_setting_payload_read_attempted=true,engine_setting_constructed=false}
            local binding_ok,binding_result=pcall(actor_binding.collect,nonce,a,binding,live,trace_epoch,canonical_anchor)
            if binding_ok then report.actor_binding=binding_result
            else report.actor_binding={status='rejected',error=tostring(binding_result):sub(1,250),operation_binding_verified=false,role_verified=false,local_owner_verified=false} end
            -- The source sequence belongs to the preceding actor-binding batch.
            -- Read values before the formal observer advances the native sequence.
            local value_ok,v=pcall(setting_values.collect,nonce,a,binding,live,trace_epoch,canonical_anchor,report.actor_binding)
            report.setting_values=value_ok and v or {status='rejected',error=tostring(v):sub(1,250),host_value_snapshot_complete=false,complete_character_setting=false}
            local formal_ok,f=pcall(formal_binding.collect,nonce,a,binding,live,trace_epoch,canonical_anchor)
            report.formal_binding=formal_ok and f or {status='rejected',error=tostring(f):sub(1,250),original_primary_proven=false,formal_generation_bound=false}
            -- The legacy reader bool is only an adapter after the real gate above.
            -- It is explicitly not treated as separate native gate evidence.
            local setting_ok,s=pcall(function()
                local observed=setting.sample(nonce,live())
                assert('0x'..observed.controller.address==controller_pointer and '0x'..observed.world.address==w.pointer and '0x'..observed.pawn.address==pawn_pointer,'setting reader live binding differs')
                return observed
            end)
            if setting_ok then
                s.native_gate_independently_verified=false;report.setting_metadata=s
            else
                report.setting_metadata={status='rejected',error=tostring(s):sub(1,250),complete_character_setting=false}
                report.error='setting metadata rejected: '..tostring(s):sub(1,200)
            end
            local spawn_ok,result=pcall(spawn.collect,live)
            if spawn_ok then
                report.spawn_layout=result
                for _,entry in ipairs(result.classes or {})do
                    if entry.status~='read' and report.error==''then report.error='spawn layout contains rejected classes' end
                end
            else report.spawn_layout={status='rejected',error=tostring(result):sub(1,250)};report.error='spawn metadata rejected: '..tostring(result):sub(1,200)end
            live()
            local encoded=json.encode(report)
            local file=assert(io.open(temporary,'wb'),'cannot open metadata output')
            local wrote,write_error=file:write(encoded,'\n');local closed,close_error=file:close()
            assert(wrote and closed,write_error or close_error);assert(os.rename(temporary,target),'cannot commit metadata output')
            log('METADATA response '..nonce..' saved; host values='..tostring(report.setting_values.host_value_snapshot_complete)..'; engine setting=false; primary unproven')
        end)
        if not okay then
            os.remove(temporary);os.remove(target)
            log('METADATA sample '..tostring(nonce)..' rejected: '..tostring(error):sub(1,250))
        end
        return okay,error
    end
    log('METADATA sampler registered; inert until fresh native F7 appearance + trace validation')
    return true
end
return M
