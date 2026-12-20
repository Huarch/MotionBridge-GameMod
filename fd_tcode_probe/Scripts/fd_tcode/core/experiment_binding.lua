-- Bind a concrete local experiment without action names or global searches.
-- All field access is reflected; unsupported layouts produce waiting. Never
-- use native offsets, PlayerId, visibility or distance to establish ownership.
local Safe = require("fd_tcode.core.safe")
local Catalog = require("fd_tcode.core.skeleton_catalog")

local Binding = {}
local local_active = false
local revision = 0
local cached = nil
local known_room = nil
local last_reason = "local_player_not_in_h"

local function address(object)
    if not Safe.is_object(object) then return nil end
    local ok, value = pcall(function() return object:GetAddress() end)
    if not ok or type(value) ~= "number" or value <= 0 then return nil end
    return value
end

-- Diagnostic metadata only. Read on binding/review, never use it to admit
-- participants, select contact bones, or gate an otherwise valid experiment.
local function experiment_metadata(performer)
    local result = {}
    for _, property in ipairs({"AnimID", "AnimName"}) do
        local ok, value = Safe.read(performer, property)
        if ok and value ~= nil then
            if type(value) ~= "string" and type(value) ~= "number" then
                local converted, text = pcall(function() return value:ToString() end)
                value = converted and type(text) == "string" and text or nil
            end
            if value ~= nil then result[property] = value end
        end
    end
    return result
end

local function montage_asset_leaf(full_name)
    local text = tostring(full_name or "")
    local leaf = string.match(text, "%.([^%.%s]+)$") or string.match(text, "/([^/%s]+)$") or text
    return leaf ~= "" and leaf or nil
end

local function resolve_experiment_label(participant_bindings, metadata)
    if type(metadata) == "table" and type(metadata.AnimName) == "string" and metadata.AnimName ~= "" then
        return metadata.AnimName
    end
    for _, binding in ipairs(participant_bindings or {}) do
        local ok, anim = pcall(function() return binding.component:GetAnimInstance() end)
        if ok and Safe.is_object(anim) then
            local m_ok, montage = pcall(function() return anim:GetCurrentActiveMontage() end)
            if m_ok and Safe.is_object(montage) then
                local asset = montage_asset_leaf(Safe.object_name(montage))
                if asset ~= nil then return asset end
            end
        end
    end
    if type(metadata) == "table" and metadata.AnimID ~= nil then
        local id_text = tostring(metadata.AnimID)
        if id_text ~= "" then return "AnimID_" .. id_text end
    end
    return "local-experiment"
end

local function same(a, b)
    local left, right = address(a), address(b)
    return left ~= nil and left == right
end

local function object_property(object, name)
    local ok, value = Safe.read(object, name)
    return ok and Safe.is_object(value) and value or nil
end

local function current_performer(room)
    local client = object_property(room, "ClientHManager")
    local controller = object_property(client, "hManager")
    return object_property(controller, "MyHPerformer")
end

local function world(object)
    local ok, value = pcall(function() return object:GetWorld() end)
    return ok and Safe.is_object(value) and value or nil
end

local function has_class(object, wanted)
    local ok, result = pcall(function()
        local class = object:GetClass()
        for _ = 1, 16 do
            if not Safe.is_object(class) then return false end
            if class:GetFName():ToString() == wanted then return true end
            class = class:GetSuperStruct()
        end
        return false
    end)
    return ok and result == true
end

local function actor_list(performer)
    local ok, result = pcall(function()
        local list = performer.AnimInstanceList
        local count = list:GetArrayNum()
        if type(count) ~= "number" or count % 1 ~= 0 or count < 1 or count > 16 then return nil end
        local actors, seen = {}, {}
        list:ForEach(function(index, parameter)
            if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > count or actors[index] then error("invalid actor index") end
            local actor = parameter:get()
            local key = address(actor)
            if key == nil or seen[key] then error("invalid or duplicate actor") end
            seen[key] = true
            actors[index] = actor
        end)
        if #actors ~= count or list:GetArrayNum() ~= count then return nil end
        return actors
    end)
    return ok and result or nil
end

local function local_scope(performer)
    if not has_class(performer, "A_HPerformer") then return nil, "performer_class_unavailable" end
    local mine_ok, mine = Safe.read(performer, "IsMyHPerformer")
    if not mine_ok or mine ~= true then return nil, "performer_not_local" end
    local room = object_property(performer, "Owner")
    if room == nil then return nil, "local_room_unavailable" end
    local local_ok, is_local = pcall(function() return room:IsLocalPlayerController() end)
    if not local_ok or is_local ~= true then return nil, "room_not_local_controller" end
    -- Playtest's local action event is the lifecycle gate. Its current scene
    -- is controller.MyHPerformer (also used by GetMyHPerformerCharacters).
    -- Room.HPerformer and client.Room are not populated in a live single room.
    local client = object_property(room, "ClientHManager")
    if client == nil then return nil, "client_manager_unavailable" end
    local controller = object_property(client, "hManager")
    if controller == nil or not same(object_property(controller, "RoomxManager"), room)
        or not same(object_property(controller, "MyHPerformer"), performer) then
        return nil, "current_performer_relationship_unavailable"
    end
    local scene_world = world(room)
    if scene_world == nil or not same(world(performer), scene_world) or not same(world(client), scene_world)
        or not same(world(controller), scene_world) then return nil, "scene_world_mismatch" end
    local actors = actor_list(performer)
    if actors == nil then return nil, "scene_actor_list_unavailable" end
    for _, actor in ipairs(actors) do
        if not same(world(actor), scene_world) or not same(object_property(actor, "Owner"), performer) then
            return nil, "scene_actor_scope_mismatch"
        end
    end
    return {performer=performer, room=room, client=client, controller=controller, world=scene_world, actors=actors}
end

local function preferred_component(item)
    local ok, instance = pcall(function() return item.component:GetAnimInstance() end)
    if not ok or not Safe.is_object(instance) then return false end
    local name = Safe.class_name(instance)
    for _, wanted in ipairs(item.entry.preferred_anim_blueprint_classes or {}) do
        if name == wanted then return true end
    end
    return false
end

local is_registered_supported = nil
local function component_live(component)
    if not Safe.is_object(component) then return false end
    if is_registered_supported ~= false then
        local ok, registered = pcall(function() return component:IsRegistered() end)
        if ok then
            is_registered_supported = true
            return registered == true
        end
        is_registered_supported = false
    end
    -- UE 5.7 exposes IsRegistered as a non-callable TrivialObject in Lua.
    -- Safe.is_object already validates UObject liveness without ProcessEvent.
    return true
end

local function display_primary(actor)
    -- Both normal and opacity bodies can own the same live AnimBP. The
    -- game's display child declares MainMesh; use that concrete relationship
    -- rather than treating a second rendering body as a second character.
    local component = object_property(actor, "DisplayCom")
    if component == nil or not same(Safe.outer(component), actor)
        or not same(world(component), world(actor)) then return nil end
    -- GetChildActor is not reflected in the current UE4SS build.
    local display = object_property(component, "ChildActor")
    if display == nil or not has_class(display, "A_CharacterDisplayComp")
        or not same(object_property(display, "Parent"), actor)
        or not same(world(display), world(actor)) then return nil end
    return object_property(display, "MainMesh"), component, display
end

local function registered_animation_primary(actor, choices)
    -- Native Playtest characters register both synchronized rendering bodies
    -- in AnimInsts. MainMesh can be unset. Follow that authored animation
    -- group only when every candidate is the same rig, asset and AnimBP.
    local first = choices[1]
    if not first or first.entry.nonhuman_direct ~= true then return nil end
    local asset = object_property(first.component, "SkinnedAsset") or object_property(first.component, "SkeletalMesh")
    if asset == nil then return nil end
    local by_instance, count, anim_class = {}, 0, nil
    for _, item in ipairs(choices) do
        if item.entry ~= first.entry or not same(object_property(actor, item.property_name), item.component)
            or not same(Safe.outer(item.component), actor) or not same(world(item.component), world(actor))
            or not component_live(item.component) or not preferred_component(item)
            or not same(object_property(item.component, "SkinnedAsset") or object_property(item.component, "SkeletalMesh"), asset) then return nil end
        local ok, instance = pcall(function() return item.component:GetAnimInstance() end)
        if not ok or not same(Safe.outer(instance), item.component) then return nil end
        local key, class = address(instance), Safe.class_name(instance)
        if key == nil or by_instance[key] or (anim_class ~= nil and class ~= anim_class) then return nil end
        anim_class = class; by_instance[key] = item; count = count + 1
    end
    local ok, selected, instances = pcall(function()
        local list = actor.AnimInsts
        local size = list:GetArrayNum()
        if type(size) ~= "number" or size % 1 ~= 0 or size < count or size > 32 then return nil end
        local values, seen, matched, chosen = {}, {}, 0, nil
        list:ForEach(function(index, parameter)
            if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > size or values[index] then error("invalid animation index") end
            local instance = parameter:get()
            local key = address(instance)
            if key == nil or seen[key] then error("invalid animation group") end
            local body = Safe.outer(instance)
            if not same(Safe.outer(body),actor) or not same(world(body),world(actor))
                or not same(world(instance),world(actor)) or not same(body:GetAnimInstance(),instance) then
                error("foreign or stale animation registration")
            end
            seen[key] = true; values[index] = instance
        end)
        if #values ~= size or list:GetArrayNum() ~= size then return nil end
        for _, instance in ipairs(values) do
            local item = by_instance[address(instance)]
            if item then matched = matched + 1; chosen = chosen or item end
        end
        if matched ~= count then return nil end
        return chosen, values
    end)
    if not ok or selected == nil then return nil end
    return selected, {kind="native-animation-group", choices=choices, instances=instances}
end

local function main_component(actor)
    local items = Catalog.primary_components_from_actor(actor)
    local choices = {}
    for _, item in ipairs(items) do
        if component_live(item.component) and same(Safe.outer(item.component), actor)
            and same(world(item.component), world(actor))
            and Catalog.is_primary_component(item.component, item.entry) then choices[#choices + 1] = item end
    end
    if #choices == 1 then return choices[1] end
    local preferred = {}
    for _, item in ipairs(choices) do
        if preferred_component(item) then
            preferred[#preferred + 1] = item
        end
    end
    if #preferred == 1 then return preferred[1] end
    if #preferred < 2 then return nil end
    local main, component, display = display_primary(actor)
    for _, item in ipairs(preferred) do
        if same(item.component, main) then
            item.primary_source = {kind="display-main-mesh", component=component, display=display}
            return item
        end
    end
    if main ~= nil then return nil end
    local item, source = registered_animation_primary(actor, preferred)
    if item then item.primary_source=source end
    return item
end

local function mesh_identity(component)
    for _, name in ipairs({"SkinnedAsset", "SkeletalMesh"}) do
        local asset = object_property(component, name)
        if asset ~= nil then return {property=name, object=asset} end
    end
    -- Some UE4SS builds expose no asset property. Exact Blueprint primary
    -- component facts still support acquisition, as in SkeletonCatalog.
    return nil
end

local PARTICIPANT_DISPLAY_NAMES = {
    ["alet-humanoid"] = "Alet",
    ["ada-humanoid"] = "ADA",
    ["male-b-humanoid"] = "Male",
    ["erika-humanoid"] = "Erika",
    ["galatea-humanoid"] = "Galatea",
    ["talon-humanoid"] = "Talon",
    ["celia-humanoid"] = "Celia",
    ["elizabeth-humanoid"] = "Elizabeth",
    ["anya-humanoid"] = "Anya",
    ["juzi-humanoid"] = "Juzi",
    ["yanshi-humanoid"] = "Yanshi",
    ["nonhuman-playtest-ue5-deepone"] = "DeepOne",
    ["nonhuman-playtest-ue5-elderthing"] = "ElderThing",
    ["nonhuman-playtest-ue5-flycreature"] = "Byakhee",
    ["nonhuman-playtest-ue5-ghast"] = "Ghast",
    ["nonhuman-playtest-ue5-ghoul"] = "Ghoul",
    ["nonhuman-playtest-ue5-greatraceofyith"] = "Tentacle",
    ["nonhuman-playtest-ue5-guge"] = "Gug",
    ["nonhuman-playtest-ue5-hippocamp_1"] = "Hippocamp",
    ["nonhuman-playtest-ue5-hound"] = "Hound",
    ["nonhuman-playtest-ue5-lloigor"] = "Lloigor",
    ["nonhuman-playtest-ue5-migo_2"] = "MiGo",
    ["nonhuman-playtest-ue5-revenantofsaaitii_1"] = "Saaitii",
    ["nonhuman-playtest-ue5-shaggai"] = "Drone",
    ["nonhuman-playtest-ue5-shantak"] = "Shantak",
    ["nonhuman-playtest-ue5-skorpios"] = "Skorpios",
    ["nonhuman-playtest-ue5-sylph"] = "Sylph",
    ["nonhuman-playtest-ue5-tchotcho"] = "TchoTcho",
    ["nonhuman-playtest-ue5-yeyan"] = "Nightgaunt",
}

local function participant_display_tag(entry)
    local id = type(entry) == "table" and tostring(entry.id or "") or ""
    if PARTICIPANT_DISPLAY_NAMES[id] then return PARTICIPANT_DISPLAY_NAMES[id] end
    if id ~= "" then return id end
    return "Unknown"
end

local function scene_item(actor)
    -- The game's experiment list includes animated props. Its native item
    -- flag separates those from contact actors without names or proximity.
    local ok, value = Safe.read(actor, "ItemCharacter")
    return ok and value == true
end

function Binding.set_active(active)
    local next_active = active == true
    if next_active ~= local_active then revision = revision + 1 end
    local_active = next_active
    if not local_active then cached = nil; known_room = nil; last_reason = "local_player_not_in_h" end
end

function Binding.invalidate()
    revision = revision + 1
    cached = nil
end

function Binding.actor_changed(actor)
    if cached ~= nil and same(object_property(actor, "Owner"), cached.scene_scope.performer) then Binding.invalidate() end
end

function Binding.validate(identity)
    if not local_active then return false, "local_player_not_in_h" end
    if type(identity) ~= "table" or identity.binding_source ~= "local_experiment_instances"
        or identity.binding_revision ~= revision then return false, "scene_binding_changed" end
    local scope, reason = local_scope(identity.scene_scope and identity.scene_scope.performer)
    if scope == nil then return false, reason end
    local old = identity.scene_scope
    if #(identity.scene_actor_bindings or {}) ~= #scope.actors then return false, "scene_participant_count_mismatch" end
    if not same(old.room, scope.room) or not same(old.client, scope.client) or not same(old.controller, scope.controller)
        or not same(old.world, scope.world) or #old.actors ~= #scope.actors then return false, "scene_generation_changed" end
    local contact_count = 0
    for index, actor in ipairs(scope.actors) do
        if not same(actor, old.actors[index]) then return false, "scene_actor_list_changed" end
        local binding = identity.scene_actor_bindings[index]
        if binding == nil or not same(binding.actor, actor) or (binding.auxiliary == true) ~= scene_item(actor) then
            return false, "scene_actor_kind_changed"
        end
        if not binding.auxiliary then
            contact_count = contact_count + 1
            if identity.participant_bindings[contact_count] ~= binding then return false, "scene_contact_list_changed" end
            if not same(Safe.outer(binding.component), actor) then return false, "scene_component_changed" end
            if not component_live(binding.component) then return false, "scene_component_unregistered_or_destroyed" end
            if not same(world(binding.component), scope.world) then return false, "scene_component_world_mismatch" end
            if Safe.object_name(binding.component) ~= binding.component_name then return false, "scene_component_renamed" end
            if binding.primary_property_readable and not same(object_property(actor,binding.primary_property),binding.component) then
                return false, "scene_primary_property_changed"
            end
            if binding.primary_source ~= nil then
                local source = binding.primary_source
                if source.kind == "native-animation-group" then
                    if display_primary(actor) ~= nil then return false, "scene_display_primary_changed" end
                    local item, current = registered_animation_primary(actor, source.choices)
                    if item == nil or not same(item.component,binding.component) or #current.instances ~= #source.instances then
                        return false, "scene_animation_group_changed"
                    end
                    for i, instance in ipairs(current.instances) do
                        if not same(instance,source.instances[i]) then return false,"scene_animation_group_changed" end
                    end
                else
                    local main, component, display = display_primary(actor)
                    if not same(main, binding.component) or not same(component, source.component)
                        or not same(display, source.display) then return false, "scene_display_primary_changed" end
                end
            end
            local current_mesh = mesh_identity(binding.component)
            if (binding.mesh_identity == nil) ~= (current_mesh == nil)
                or (binding.mesh_identity and (binding.mesh_identity.property ~= current_mesh.property
                    or not same(current_mesh.object, binding.mesh_identity.object))) then
                return false, "scene_mesh_changed"
            end
        end
    end
    if contact_count == 0 or contact_count ~= #identity.participant_bindings then return false, "scene_contact_list_changed" end
    return true
end

local function fast_validate(identity)
    if not local_active then return false, "local_player_not_in_h" end
    if type(identity) ~= "table" or identity.binding_source ~= "local_experiment_instances"
        or identity.binding_revision ~= revision then return false, "scene_binding_changed" end
    local old = identity.scene_scope
    if type(old) ~= "table" or not Safe.is_object(old.performer) or not Safe.is_object(old.world) then
        return false, "scene_generation_changed"
    end
    local bindings = identity.participant_bindings or {}
    if #bindings == 0 then return false, "scene_contact_list_changed" end
    for _, binding in ipairs(bindings) do
        if not Safe.is_object(binding.actor) or not Safe.is_object(binding.component) then
            return false, "scene_component_unregistered_or_destroyed"
        end
    end
    return true
end

function Binding.sample(registry, refresh)
    if not local_active then return nil, "local_player_not_in_h" end
    if cached ~= nil and not refresh then
        local ok, reason = fast_validate(cached)
        if ok then return cached end
        cached = nil; last_reason = reason
    end
    local ready = registry.ensure()
    if not ready then return nil, "scene_component_registry_unavailable" end
    if cached ~= nil then
        local valid, reason = Binding.validate(cached)
        if valid and not refresh then return cached end
        cached = nil; last_reason = reason
    end
    local scopes, seen = {}, {}
    local function admit(performer)
        local key = address(performer)
        if key == nil or seen[key] then return end
        seen[key] = true
        local scope, reason = local_scope(performer)
        if scope ~= nil then scopes[#scopes + 1] = scope else last_reason = reason end
    end
    if known_room ~= nil then admit(current_performer(known_room)) end
    local items = registry.items()
    if #items > 256 then return nil, "scene_discovery_budget_exceeded" end
    for _, component in ipairs(items) do
        local actor = Safe.outer(component)
        local performer = object_property(actor, "Owner")
        admit(performer)
        if has_class(performer,"A_HPerformer") then
            local room = object_property(performer,"Owner")
            -- A stale seed may locate the room, but only the room's current,
            -- fully validated relationship may supply a replacement group.
            admit(current_performer(room))
        end
    end
    if #scopes == 0 then return nil, last_reason == "local_player_not_in_h" and "local_scene_unavailable" or last_reason end
    if #scopes ~= 1 then return nil, "local_scene_ambiguous" end
    local scope = scopes[1]
    local identity = {binding_source="local_experiment_instances", binding_revision=revision, scene_scope=scope,
        -- Diagnostic label only. No action ID, role count or phase whitelist.
        hanime_id="local-experiment", category="all_contacts", phase="experiment",
        recognition_source="local_experiment_instances", scene_actor_bindings={}, participant_bindings={}, participant_components={}}
    identity.experiment = experiment_metadata(scope.performer)
    for index, actor in ipairs(scope.actors) do
        if scene_item(actor) then
            identity.scene_actor_bindings[index] = {actor=actor, auxiliary=true}
        else
            local chosen = main_component(actor)
            if chosen == nil then return nil, "scene_primary_component_ambiguous_or_missing" end
            local binding = {actor=actor, component=chosen.component, component_name=Safe.object_name(chosen.component),
                catalog_entry=chosen.entry, catalog_role=chosen.role,
                component_evidence={method="local-scene-primary-component"}, participant_tag=participant_display_tag(chosen.entry),
                participant_slot="actor:" .. tostring(index), participant_priority=index-1,
                mesh_identity=mesh_identity(chosen.component)}
            binding.primary_source=chosen.primary_source
            binding.primary_property=chosen.property_name
            binding.primary_property_readable=chosen.property_name ~= nil and same(object_property(actor,chosen.property_name),chosen.component)
            -- Session-scoped concrete instance identity. A new performer or mesh
            -- must not inherit a previous group's contact history at the receiver.
            binding.instance_key = table.concat({tostring(address(scope.performer)), tostring(address(chosen.component)),
                binding.mesh_identity and tostring(address(binding.mesh_identity.object)) or "blueprint-primary"}, ":")
            identity.scene_actor_bindings[index] = binding
            identity.participant_bindings[#identity.participant_bindings+1] = binding
            identity.participant_components[#identity.participant_components+1] = chosen.component
        end
    end
    local valid, reason = Binding.validate(identity)
    if not valid then return nil, reason end
    identity.hanime_id = resolve_experiment_label(identity.participant_bindings, identity.experiment)
    cached = identity
    known_room = scope.room
    return identity
end

return Binding
