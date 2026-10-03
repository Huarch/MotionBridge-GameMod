-- Explicit sampling only. Called in the game thread by the trace sampler.
-- Getter data cannot supply a complete F_CharacterSetting; no setting is applied.
local M={}
function M.open(directory,log)
    local captured,why=package.loadlib(directory..'fd_pose_appearance_probe_v01.dll','appearance_capture')
    if not captured then log('APPEARANCE DISABLED: '..tostring(why));return false end
    -- These module loads register the sampler only; no startup game state read.
    local integrated,integration_error=pcall(function()
        return dofile(directory..'metadata_integration.lua').open(directory,log)
    end)
    if not integrated then log('METADATA DISABLED: '..tostring(integration_error))end
    local function valid(o)
        local ok,result=pcall(function() return o and o:IsValid() end)
        return ok and result==true
    end
    local function address(o)
        assert(valid(o),'invalid reflected object')
        local p=o:GetAddress();assert(type(p)=='number' and p>0 and p%1==0,'invalid object address');return p
    end
    local function actual(o)
        if not valid(o) then return false end
        local ok,name=pcall(function() return o:GetFullName() end)
        return ok and type(name)=='string' and not name:find('Default__',1,true)
    end
    local function sample(nonce)
        assert(type(nonce)=='string' and #nonce>0 and #nonce<=64 and nonce:match('^[%w_-]+$'),'invalid sampling nonce')
        assert(type(FindAllOf)=='function' and type(StaticFindObject)=='function','UE4SS reflection unavailable')
        local selected,world
        for _,controller in pairs(FindAllOf('PlayerController') or {}) do
            if actual(controller) then
                -- A reflected native predicate establishes local ownership;
                -- object class/count alone is insufficient.
                local ok,local_player=pcall(function() return controller:IsLocalPlayerController() end)
                if ok and local_player==true then
                    assert(not selected,'multiple local PlayerControllers; refusing ambiguous scope')
                    -- Matching UE4SS UEHelpers reads the reflected Pawn property.
                    -- GetPawn may resolve to a non-callable TrivialObject here.
                    local pawn=controller.Pawn;assert(actual(pawn),'local pawn unavailable; wait for stable play world')
                    local candidate=controller:GetWorld();assert(valid(candidate),'local world unavailable')
                    assert(address(pawn:GetWorld())==address(candidate),'pawn/controller world mismatch')
                    selected,world=controller,candidate
                end
            end
        end
        assert(selected and world,'no stable local PlayerController')
        local pc=StaticFindObject('/Script/Engine.PlayerController')
        local rc=StaticFindObject('/Script/Paralogue.RolesSystemProxy')
        local wc=StaticFindObject('/Script/Engine.World')
        local response=directory..'appearance-snapshot.json'
        local old=io.open(response,'rb');if old then old:close();assert(os.remove(response),'cannot remove previous appearance response') end
        local line=string.format('FDAP1 %s %x %x %x %x %x\n',nonce,address(selected),address(world),address(pc),address(rc),address(wc))
        local file,error=io.open(directory..'appearance-request.txt','wb');assert(file,error)
        local wrote,write_error=file:write(line);local closed,close_error=file:close();assert(wrote and closed,write_error or close_error)
        captured()
        file=assert(io.open(response,'rb'),'native appearance response unavailable');local raw=file:read(32769);file:close()
        assert(raw and #raw<=32768,'appearance response oversized')
        -- The independent offline parser validates the complete JSON schema.
        -- These local checks prevent silent stale or wrong-nonce sampling.
        assert(raw:find('"schema":"fd%-pose%-appearance%-probe/v1"') and raw:find('"nonce":"'..nonce..'"',1,true),'invalid/stale appearance response')
        if type(FD_POSE_METADATA_SAMPLE)=='function' then
            -- Metadata has its own strict native/trace gate. A rejected metadata
            -- sample does not turn a successful native appearance reply stale.
            local ok,error=pcall(FD_POSE_METADATA_SAMPLE,nonce,raw,{controller=selected,world=world})
            if not ok then log('METADATA integration unavailable: '..tostring(error))end
        end
        log('APPEARANCE response '..nonce..' received; complete_character_setting=false; read appearance-snapshot.json for getter readiness')
        return true
    end
    _G.FD_POSE_APPEARANCE_SAMPLE=function(nonce)
        local ok,error=pcall(sample,nonce)
        if not ok then
            log('APPEARANCE sample '..tostring(nonce)..' unavailable: '..tostring(error))
            -- A failed local binding produces no new snapshot. Never reuse old.
            os.remove(directory..'appearance-snapshot.json')
        end
        return ok,error
    end
    log('APPEARANCE sampler registered; getter-only diagnostic; full setting unavailable')
    return true
end
return M
