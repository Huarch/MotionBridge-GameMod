-- Demo UE4.25 instance scope. Source: HSceneManager/VRManager own the
-- HAnimManager component; SetupTargets writes four IHAnimActor slots into
-- AnimInstanceList. AnimState=0 is room idle; preparation starts at state 1.
-- AllTragets is a spawn cache containing other groups and props: never use it.
local Safe = require("fd_tcode.core.safe")
local Catalog = require("fd_tcode.core.skeleton_catalog")
local Binding = {}
local cached, known_controller = nil, nil
local revision = 0
local slot_fields = {"FemaleAnimInstance", "TargetAAnimInstance", "TargetBAnimInstance", "TargetCAnimInstance"}

local function raw_address(object)
    if object == nil then return 0 end
    local ok, value = pcall(function() return object:GetAddress() end)
    if ok and type(value) == "number" and value >= 0 and value % 1 == 0 then return value end
    return nil
end

local function same(left, right)
    local key = raw_address(left)
    return Safe.is_object(left) and Safe.is_object(right) and key ~= nil and key > 0 and key == raw_address(right)
end

local function property(object, name)
    local ok, value = Safe.read(object, name)
    return ok and Safe.is_object(value) and value or nil
end

local function world(object)
    local ok, value = pcall(function() return object:GetWorld() end)
    return ok and Safe.is_object(value) and value or nil
end

local function has_class(object, name)
    local ok, result = pcall(function()
        local class = object:GetClass()
        for _ = 1, 16 do
            if not Safe.is_object(class) then return false end
            if class:GetFName():ToString() == name then return true end
            class = class:GetSuperStruct()
        end
        return false
    end)
    return ok and result == true
end

local function owner(object)
    local ok, value = pcall(function() return object:GetOwner() end)
    return ok and Safe.is_object(value) and value or nil
end

local function integer_property(object, name)
    local ok, value = Safe.read(object, name)
    if ok and type(value) == "number" and value % 1 == 0 then return value end
    return nil
end

local function actors_from_slots(animation, scene_world)
    local ok, actors, slots = pcall(function()
        local array = animation.AnimInstanceList
        -- SetupTargets always creates four slots; B/C may contain null
        -- interface values. A non-null invalid UObject is never a vacant slot.
        if array:GetArrayNum() ~= 4 then return nil end
        local current, values, visited, seen = {}, {}, {}, {}
        array:ForEach(function(index, parameter)
            if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > 4 or visited[index] then error("slot index") end
            visited[index] = true
            local actor = parameter:get()
            local key = raw_address(actor)
            if key == nil then error("unreadable interface") end
            if key > 0 then
                if not Safe.is_object(actor) or seen[key] or not has_class(actor, "BaseAnimCharacter_C")
                    or not same(world(actor), scene_world) then error("invalid actor scope") end
                seen[key] = true
                current[#current + 1] = {actor=actor, slot=index}
                values[index] = actor
            end
        end)
        if #current == 0 or values[1] == nil or array:GetArrayNum() ~= 4 then return nil end
        for index, field in ipairs(slot_fields) do
            if not visited[index] then return nil end
            local readable, value = Safe.read(animation, field)
            if not readable then return nil end
            if values[index] then
                if not same(value, values[index]) then return nil end
            elseif raw_address(value) ~= 0 then return nil end
        end
        return current, values
    end)
    if not ok or actors == nil then return nil end
    return actors, slots
end

local function local_scope(controller)
    if not has_class(controller, "HSceneManager_C") and not has_class(controller, "VRManager_C") then
        return nil, "scene_controller_class_unavailable"
    end
    local ok, local_controller = pcall(function() return controller:IsLocalPlayerController() end)
    if not ok or local_controller ~= true then return nil, "scene_controller_not_local" end
    local player = property(controller, "Player")
    if not has_class(player, "LocalPlayer") or not same(property(player, "PlayerController"), controller) then
        return nil, "scene_local_player_mismatch"
    end
    local animation = property(controller, "AnimManager")
    local group = property(controller, "CharacterGroupManager")
    local scene_world = world(controller)
    if animation == nil or group == nil or scene_world == nil
        or not has_class(animation, "HAnimManager_C") or not has_class(group, "CharacterGroupManager_C")
        or not same(owner(animation), controller) or not same(owner(group), controller)
        or not same(world(animation), scene_world) or not same(world(group), scene_world) then
        return nil, "scene_manager_scope_mismatch"
    end
    local state = integer_property(animation, "AnimState")
    if state == nil or state < 0 or state > 15 then return nil, "scene_state_unavailable" end
    local scope = {controller=controller, player=player, animation=animation, group=group, world=scene_world, active=state~=0}
    if not scope.active then return scope end
    -- AnimState is a requested state and can outlive a stopped Montage.
    -- CheckAnimStateChange refreshes PrevAnimState from the main actor's
    -- actual Montage section. Zero/unreadable means waiting, not no contact.
    local playing_state = integer_property(animation, "PrevAnimState")
    if playing_state == nil or playing_state < 1 or playing_state > 15 then return nil, "scene_playback_unavailable" end
    local current_group = integer_property(group, "CurrentGroup")
    if current_group == nil or current_group < 0 then return nil, "scene_group_unavailable" end
    local actors, slots = actors_from_slots(animation, scene_world)
    if actors == nil then return nil, "scene_actor_slots_unavailable" end
    scope.actors, scope.slots, scope.group_id = actors, slots, current_group
    scope.requested_state, scope.playing_state = state, playing_state
    return scope
end

local function mesh_identity(component)
    for _, name in ipairs({"SkeletalMesh", "SkinnedAsset"}) do
        local value = property(component, name)
        if value ~= nil then return {property=name, object=value} end
    end
    return nil
end

local function component_live(component)
    if not Safe.is_object(component) then return false end
    local ok, registered = pcall(function() return component:IsRegistered() end)
    if ok then return registered == true end
    -- Demo UE4.25 does not expose IsRegistered to Lua. Require a current
    -- animation instance owned by this component instead of treating an
    -- unavailable API as either an explicit false or unconditional success.
    -- Scope/body membership and complete bone transforms are checked as well.
    local anim_ok, anim = pcall(function() return component:GetAnimInstance() end)
    return anim_ok and Safe.is_object(anim) and same(Safe.outer(anim), component)
end

local function current_body(actor, component)
    local ok, result = pcall(function()
        local parts = actor.BodyParts
        local count = parts:GetArrayNum()
        if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 64 then return false end
        local found = false
        parts:ForEach(function(_, parameter)
            if same(parameter:get(), component) then found = true end
        end)
        return found and parts:GetArrayNum() == count
    end)
    return ok and result == true
end

local function scene_item(actor)
    -- Demo BaseAnimCharacter declares ItemCharacter; the five scene prop
    -- Blueprints set it true. This classification does not open the gate.
    local ok, value = Safe.read(actor, "ItemCharacter")
    return ok and value == true
end

function Binding.clear()
    revision = revision + 1
    cached, known_controller = nil, nil
end

function Binding.validate(identity)
    if type(identity) ~= "table" or identity.binding_source ~= "demo_local_experiment_instances"
        or identity.binding_revision ~= revision then return false, "scene_binding_changed" end
    local old = identity.scene_scope
    local scope, reason = local_scope(old and old.controller)
    if scope == nil then return false, reason end
    if not scope.active then return false, "local_player_not_in_h" end
    if not same(old.player, scope.player) or not same(old.animation, scope.animation)
        or not same(old.group, scope.group) or not same(old.world, scope.world)
        or old.group_id ~= scope.group_id or #(identity.scene_actor_bindings or {}) ~= #scope.actors then
        return false, "scene_generation_changed"
    end
    local contact_count = 0
    for index, item in ipairs(scope.actors) do
        local binding = identity.scene_actor_bindings[index]
        if binding == nil or binding.source_slot ~= item.slot or not same(binding.actor, item.actor)
            or (binding.auxiliary == true) ~= scene_item(item.actor) then return false, "scene_actor_list_changed" end
        if binding.auxiliary then
            if item.slot == 1 then return false, "scene_primary_actor_is_item" end
        else
            if not same(Safe.outer(binding.component), item.actor) then return false, "scene_component_changed" end
            if not component_live(binding.component) or not current_body(item.actor, binding.component) or not same(world(binding.component), scope.world)
                or Safe.object_name(binding.component) ~= binding.component_name then return false, "scene_component_changed" end
            local mesh = mesh_identity(binding.component)
            if (binding.mesh_identity == nil) ~= (mesh == nil) or (mesh and
                (binding.mesh_identity.property ~= mesh.property or not same(binding.mesh_identity.object, mesh.object))) then
                return false, "scene_mesh_changed"
            end
            contact_count = contact_count + 1
            if identity.participant_bindings[contact_count] ~= binding then return false, "scene_contact_list_changed" end
        end
    end
    if contact_count == 0 or contact_count ~= #identity.participant_bindings then return false, "scene_contact_list_changed" end
    -- Diagnostic state follows the cached identity at sampling frequency.
    -- It does not change stable keys, phase admission or participant scope.
    identity.experiment_requested_state = scope.requested_state
    identity.experiment_playing_state = scope.playing_state
    -- A stage boundary is output-transition metadata, never a discovery gate
    -- or a new geometry/participant binding.
    identity.phase = "experiment:" .. tostring(scope.playing_state)
    return true
end

local PARTICIPANT_DISPLAY_NAMES = {
    ["alet-humanoid"] = "Alet",
    ["male-b-humanoid"] = "Male",
    ["erika-humanoid"] = "Erika",
    ["galatea-humanoid"] = "Galatea",
    ["anya-humanoid"] = "Anya",
    ["juzi-humanoid"] = "Juzi",
    ["yanshi-humanoid"] = "Yanshi",
    ["nonhuman-demo-ue4.25-byakhee"] = "Byakhee",
    ["nonhuman-demo-ue4.25-deepone"] = "DeepOne",
    ["nonhuman-demo-ue4.25-elderthingsupplemental"] = "ElderThing",
    ["nonhuman-demo-ue4.25-ghast"] = "Ghast",
    ["nonhuman-demo-ue4.25-hound"] = "Hound",
    ["nonhuman-demo-ue4.25-lloigor"] = "Lloigor",
    ["nonhuman-demo-ue4.25-shaggaisupplemental"] = "Drone",
    ["nonhuman-demo-ue4.25-skorpiossupplemental"] = "Skorpios",
    ["nonhuman-demo-ue4.25-sylph"] = "Sylph",
    ["nonhuman-demo-ue4.25-tentacle"] = "Tentacle",
}

local function participant_display_tag(entry)
    local id = type(entry) == "table" and tostring(entry.id or "") or ""
    if PARTICIPANT_DISPLAY_NAMES[id] then return PARTICIPANT_DISPLAY_NAMES[id] end
    if id ~= "" then return id end
    return "Unknown"
end

function Binding.sample(registry)
    local scope, reason
    if known_controller ~= nil then scope, reason = local_scope(known_controller) end
    if scope == nil then
        cached, known_controller = nil, nil
        local scopes, seen = {}, {}
        for _, class in ipairs({"HSceneManager_C", "VRManager_C"}) do
            local ok, controllers = pcall(FindAllOf, class)
            if ok and controllers ~= nil then
                local count = 0
                for _, controller in pairs(controllers) do
                    count = count + 1
                    if count > 16 then return nil, "scene_controller_discovery_budget", "waiting" end
                    local key = raw_address(controller)
                    if key and not seen[key] then
                        seen[key] = true
                        local candidate, candidate_reason = local_scope(controller)
                        if candidate then scopes[#scopes+1] = candidate else reason = candidate_reason end
                    end
                end
            end
        end
        if #scopes ~= 1 then return nil, #scopes>1 and "scene_local_controller_ambiguous" or reason or "local_scene_unavailable", "waiting" end
        scope = scopes[1]
        known_controller = scope.controller
    end
    if not scope.active then cached=nil;return nil, "local_player_not_in_h", "inactive" end
    if cached ~= nil and Binding.validate(cached) then return cached end
    cached = nil
    if not registry.ensure() then return nil, "scene_component_registry_unavailable", "waiting" end
    local components = registry.items()
    if #components > 256 then return nil, "scene_component_budget", "waiting" end
    local identity = {binding_source="demo_local_experiment_instances", binding_revision=revision, scene_scope=scope,
        hanime_id="local-experiment", category="all_contacts", phase="experiment",
        recognition_source="demo_local_experiment_instances", scene_actor_bindings={}, participant_bindings={}, participant_components={}}
    for index, item in ipairs(scope.actors) do
        local chosen
        if scene_item(item.actor) then
            if item.slot == 1 then return nil, "scene_primary_actor_is_item", "waiting" end
            chosen = {actor=item.actor, source_slot=item.slot, auxiliary=true}
        else
            for _, component in ipairs(components) do
                if same(Safe.outer(component), item.actor) and component_live(component) and same(world(component), scope.world)
                    and current_body(item.actor, component) then
                    local role, entry, evidence = Catalog.match_component(component)
                    if entry and Catalog.is_primary_component(component, entry) then
                        if chosen then return nil, "scene_primary_component_ambiguous", "waiting" end
                        chosen = {actor=item.actor, component=component, component_name=Safe.object_name(component), catalog_entry=entry,
                            catalog_role=role, component_evidence=evidence, participant_tag=participant_display_tag(entry), source_slot=item.slot,
                            participant_slot="actor:"..tostring(item.slot), participant_priority=index-1, mesh_identity=mesh_identity(component)}
                    end
                end
            end
            if chosen == nil then return nil, "scene_primary_component_unavailable", "waiting" end
            chosen.instance_key = table.concat({tostring(raw_address(scope.controller)), tostring(raw_address(scope.animation)), tostring(scope.group_id),
                tostring(raw_address(item.actor)), tostring(raw_address(chosen.component)),
                chosen.mesh_identity and tostring(raw_address(chosen.mesh_identity.object)) or "blueprint-primary"}, ":")
            identity.participant_bindings[#identity.participant_bindings+1] = chosen
            identity.participant_components[#identity.participant_components+1] = chosen.component
        end
        identity.scene_actor_bindings[index] = chosen
    end
    local valid, error = Binding.validate(identity)
    if not valid then return nil, error, "waiting" end
    cached = identity
    return identity
end

return Binding
