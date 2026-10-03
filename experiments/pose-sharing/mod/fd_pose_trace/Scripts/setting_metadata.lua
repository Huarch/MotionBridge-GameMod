-- Standalone, inert metadata reader. No keys, hooks, timers, file writes or setters.
-- Caller MUST use ExecuteInGameThread after the existing exact-build gate succeeds.
-- Metadata and scalar observations are evidence only, never an executable setting.
local M = {}
local function valid(o)
    local ok, value = pcall(function() return o and o:IsValid() end)
    return ok and value == true
end
local function addr(o)
    assert(valid(o), 'invalid reflected object')
    local value = o:GetAddress()
    assert(type(value)=='number' and value>0 and value%1==0, 'invalid object address')
    return value
end
local function actual(o)
    return valid(o) and not o:GetFullName():find('Default__', 1, true)
end
local function object_info(o)
    return {name=o:GetFullName(), address=string.format('%x',addr(o)),
            index_serial_verified=false}
end
local function fields(cls, depth, budget, seen)
    assert(valid(cls), 'reflection type unavailable')
    local name = cls:GetFullName()
    local result = {type_name=name, properties={}}
    if seen[name] or depth>4 then result.recursion_omitted=true; return result end
    seen[name] = true
    -- Current SDK ForEachProperty enumerates declared properties only.
    -- Walk super structs explicitly or inherited female/character data is lost.
    local current,levels,super_seen = cls,0,{}
    while valid(current) do
        levels=levels+1
        assert(levels<=32,'metadata inheritance budget exceeded')
        local declaring_type=current:GetFullName()
        assert(not super_seen[declaring_type],'metadata inheritance cycle')
        super_seen[declaring_type]=true
        current:ForEachProperty(function(prop)
        budget.n = budget.n+1
        assert(budget.n<=1024, 'metadata property budget exceeded')
        local property_name = prop:GetFName():ToString()
        local kind = prop:GetClass():GetFName():ToString()
        local item = {name=property_name, kind=kind, offset=prop:GetOffset_Internal(),
                      declaring_type=declaring_type}
        assert(type(item.offset)=='number' and item.offset%1==0 and item.offset>=0 and item.offset<1048576,
               'invalid reflected property offset')
        if kind=='StructProperty' then
            item.structure = fields(prop:GetStruct(),depth+1,budget,seen)
        elseif kind=='ArrayProperty' then
            local inner = prop:GetInner()
            item.inner_kind = inner:GetClass():GetFName():ToString()
            if item.inner_kind=='StructProperty' then
                item.structure = fields(inner:GetStruct(),depth+1,budget,seen)
            end
        end
        result.properties[#result.properties+1] = item
        -- Continue with implicit nil. Matching SDK get_bool consumes false,
        -- then ForEachProperty discards index 2 again and corrupts its callback.
        end)
        current=current:GetSuperStruct()
    end
    result.inheritance_levels=levels
    seen[name] = nil
    return result
end

function M.sample(nonce, build_gate_passed)
    -- This argument is a caller contract, not an independently checked hash.
    assert(build_gate_passed==true,'existing native exact-build gate required')
    assert(type(nonce)=='string' and #nonce>0 and #nonce<=64 and nonce:match('^[%w_-]+$'),
           'invalid sampling nonce')
    assert(type(FindAllOf)=='function','UE4SS reflection unavailable')
    local controller
    for _,candidate in pairs(FindAllOf('PlayerController') or {}) do
        if actual(candidate) and candidate:IsLocalPlayerController()==true then
            assert(not controller,'multiple local controllers; refusing ambiguous ownership')
            controller=candidate
        end
    end
    assert(controller,'no local player controller')
    -- Matching SDK UEHelpers uses the reflected Pawn property; GetPawn can
    -- resolve to a non-callable TrivialObject in this game / Lua binding.
    local world, pawn = controller:GetWorld(),controller.Pawn
    assert(valid(world) and actual(pawn),'stable local world and pawn required')
    assert(addr(pawn:GetWorld())==addr(world),'local pawn/controller world mismatch')
    local budget={n=0}
    local report={schema='fd-local-setting-metadata/v1',nonce=nonce,
        read_only=true, metadata_only=false, metadata_and_binding_observations_only=true,
        actor_identity_values_read=true, no_setting_payload_read=true,
        complete_character_setting=false,
        game_thread_asserted_by_caller=true, process_identity_verified=false,
        controller=object_info(controller), world=object_info(world),pawn=object_info(pawn),
        pawn_metadata=fields(pawn:GetClass(),0,budget,{})}

    -- Diagnostic enum observation is not the current-role selection authority.
    local ok,character=pcall(function() return pawn.Character end)
    if ok and type(character)=='number' and character%1==0 and character>=0 and character<=255 then
        report.pawn_character=character
        report.pawn_character_is_scalar_observation=true
    end
    -- Inspect only the metadata type of the component referenced by this pawn.
    -- Its owner/index/serial are not established, so no component state is read.
    local component_ok,component=pcall(function()return pawn.CachedSuitCom end)
    if component_ok and valid(component) then
        report.referenced_suit_component=object_info(component)
        report.referenced_suit_component.owner_verified=false
        report.referenced_suit_component_metadata=fields(component:GetClass(),0,budget,{})
    end
    -- Local appearance manager is attributed only by its exact Character pointer
    -- matching this local pawn. Same-world managers with another actor are excluded.
    for _,manager in pairs(FindAllOf('A_PreviewCharacterManager') or {}) do
        if actual(manager) and addr(manager:GetWorld())==addr(world) then
            local got,character_actor=pcall(function() return manager.Character end)
            if got and valid(character_actor) and addr(character_actor)==addr(pawn) then
                assert(not report.appearance_manager,'multiple pawn-bound appearance managers')
                report.appearance_manager=object_info(manager)
                report.appearance_manager_metadata=fields(manager:GetClass(),0,budget,{})
            end
        end
    end
    report.metadata_property_count=budget.n
    -- No raw struct/array is copied or exposed. GetPlayerRoles and clothes getters
    -- are deliberately not invoked by this module; this first captures metadata.
    return report
end
return M
