-- Local-player gated experiment detector for all-contact skeleton sampling.
-- Opens only on verified OnLocalPlayerActionChanged transitions and binds the
-- live local performer's actor list via ExperimentBinding.

local Config = require("fd_tcode.config")
local ComponentRegistry = require("fd_tcode.core.hanime_component_registry")
local ExperimentBinding = require("fd_tcode.core.experiment_binding")
local Log = require("fd_tcode.core.log")
local Safe = require("fd_tcode.core.safe")
local SkeletonCatalog = require("fd_tcode.core.skeleton_catalog")

local HAnimeDetector = {
    active = nil,
    local_action_active = false,
    transition_review_requested = false,
    component_discovery_pending = true,
    component_discovery_delay_frames = 2,
    component_discovery_attempts = 1,
    component_discovery_classes = {},
    direct_actor_queue_succeeded = false,
    actor_component_generation = 0,
}

local RECOVERY_ANIM_CLASS_PRIORITY = {
    "AMBP_Alet_HAnim_C", "AMBP_Male_C", "AMBP_ADA_C", "AMBP_Anya_H_Anim_C",
    "AMBP_Erika_C", "AMBP_Gala_C", "AMBP_Juzi_C", "AMBP_Sylph_C",
    "AMBP_Talon_C", "AMBP_Yanshi_C", "AMBP_Celia_C", "AMBP_Elizabeth_C",
    "AMBP_DeepOne_C", "AMBP_Ghast_C", "AMBP_Ghoul_C", "AMBP_Gug_C",
    "AMBP_Hound_HAnim_C", "AMBP_Hippocamp_C", "AMBP_Saaitii_C",
    "AMBP_Byakhee_C", "AMBP_Drone_C", "AMBP_ElderThing_C", "AMBP_Lloigor_C",
    "AMBP_Migo_warrior_C", "AMBP_nightgaunt_C", "AMBP_Shantak_C",
    "AMBP_Skorpios_C", "AMBP_TchoTcho_C", "AMBP_Tentacle_C",
}

local function requested_anim_classes()
    local result, seen = {}, {}
    for class_name in pairs(HAnimeDetector.component_discovery_classes or {}) do
        if Config.hanime_anim_blueprint_classes[class_name] == true and not seen[class_name] then
            seen[class_name] = true
            table.insert(result, class_name)
        end
    end
    if #result == 0 then
        for _, class_name in ipairs(RECOVERY_ANIM_CLASS_PRIORITY) do
            if Config.hanime_anim_blueprint_classes[class_name] == true and not seen[class_name] then
                seen[class_name] = true
                table.insert(result, class_name)
            end
        end
    end
    return result
end

local function refresh_requested_components()
    if HAnimeDetector.component_discovery_pending ~= true then
        return
    end
    if HAnimeDetector.component_discovery_delay_frames > 0 then
        HAnimeDetector.component_discovery_delay_frames = HAnimeDetector.component_discovery_delay_frames - 1
        return
    end

    local refreshed = type(FindFirstOf) == "function"
    local queued, found_instances, resolved_components = 0, 0, 0
    if refreshed then
        for _, class_name in ipairs(requested_anim_classes()) do
            local find_ok, anim_instance = pcall(FindFirstOf, class_name)
            if find_ok and Safe.is_object(anim_instance) then
                found_instances = found_instances + 1
                local component_ok, component = pcall(function()
                    return anim_instance:GetOwningComponent()
                end)
                if not component_ok or not Safe.is_object(component) then
                    component = Safe.outer(anim_instance)
                    component_ok = Safe.is_object(component)
                end
                if component_ok and Safe.is_object(component) then
                    local primary = SkeletonCatalog.resolve_primary_sibling(component)
                    if Safe.is_object(primary) then
                        component = primary
                    end
                    resolved_components = resolved_components + 1
                    ComponentRegistry.queue(component)
                    queued = queued + 1
                end
                component = nil
            end
            anim_instance = nil
            if next(HAnimeDetector.component_discovery_classes or {}) == nil
                and resolved_components >= 2
            then
                break
            end
        end
    end
    HAnimeDetector.component_discovery_attempts = HAnimeDetector.component_discovery_attempts - 1
    Log.info(string.format(
        "HAnime exact AnimBP cache refresh ok=%s found=%d components=%d queued=%d cached=%d attemptsLeft=%d",
        tostring(refreshed),
        found_instances,
        resolved_components,
        queued,
        #ComponentRegistry.items(),
        math.max(0, HAnimeDetector.component_discovery_attempts)
    ))
    if HAnimeDetector.component_discovery_attempts > 0 then
        HAnimeDetector.component_discovery_delay_frames = 2
    else
        HAnimeDetector.component_discovery_pending = false
    end
end

local function status(state, active, reason)
    return {
        state = state,
        active = active == true,
        identity = active and HAnimeDetector.active or nil,
        reason = reason,
        montage_count = 0,
        matched_montage_count = 0,
        unknown_montage_count = 0,
        unknown_assets = {},
        hanime_anim_blueprint_count = 0,
        hanime_anim_blueprints = {},
        visible_anim_blueprint_count = 0,
        visible_anim_blueprint_labels = {},
        scene_state = {},
    }
end

function HAnimeDetector.sample()
    if HAnimeDetector.local_action_active ~= true then
        return status("inactive", false, "local_player_not_in_h")
    end
    if HAnimeDetector.component_discovery_pending == true then
        refresh_requested_components()
    end
    local identity, reason = ExperimentBinding.sample(
        ComponentRegistry,
        HAnimeDetector.transition_review_requested
    )
    HAnimeDetector.transition_review_requested = false
    HAnimeDetector.active = identity
    if identity ~= nil then
        HAnimeDetector.component_discovery_pending = false
        HAnimeDetector.component_discovery_attempts = 0
        HAnimeDetector.component_discovery_classes = {}
    end
    return status(identity and "active" or "waiting", identity ~= nil, reason)
end

function HAnimeDetector.clear_cache()
    ExperimentBinding.invalidate()
    ComponentRegistry.clear()
    HAnimeDetector.active = nil
    HAnimeDetector.transition_review_requested = false
    HAnimeDetector.component_discovery_pending = false
    HAnimeDetector.component_discovery_delay_frames = 0
    HAnimeDetector.component_discovery_attempts = 0
    HAnimeDetector.component_discovery_classes = {}
    HAnimeDetector.direct_actor_queue_succeeded = false
    HAnimeDetector.actor_component_generation = 0
end

function HAnimeDetector.set_local_action_active(active)
    active = active == true
    ExperimentBinding.set_active(active)
    if HAnimeDetector.local_action_active == active then
        return false
    end
    HAnimeDetector.local_action_active = active
    if active then
        HAnimeDetector.transition_review_requested = true
    else
        HAnimeDetector.clear_cache()
    end
    return true
end

function HAnimeDetector.request_component_discovery(class_names)
    local actor_scoped_request = type(class_names) == "table" and #class_names > 0
    if actor_scoped_request and HAnimeDetector.direct_actor_queue_succeeded == true then
        HAnimeDetector.direct_actor_queue_succeeded = false
        HAnimeDetector.transition_review_requested = true
        return false
    end
    HAnimeDetector.direct_actor_queue_succeeded = false
    HAnimeDetector.component_discovery_pending = true
    HAnimeDetector.component_discovery_delay_frames = 2
    HAnimeDetector.component_discovery_attempts = 3
    HAnimeDetector.transition_review_requested = true
    for _, class_name in ipairs(type(class_names) == "table" and class_names or {}) do
        HAnimeDetector.component_discovery_classes[tostring(class_name)] = true
    end
    return true
end

function HAnimeDetector.queue_component(component)
    ComponentRegistry.queue(component)
    HAnimeDetector.transition_review_requested = true
end

function HAnimeDetector.queue_actor_components(actor)
    ExperimentBinding.actor_changed(actor)
    local items = SkeletonCatalog.primary_components_from_actor(actor)
    HAnimeDetector.actor_component_generation = HAnimeDetector.actor_component_generation + 1
    local actor_generation = HAnimeDetector.actor_component_generation
    for _, item in ipairs(items) do
        ComponentRegistry.queue(item.component, {
            actor_generation = actor_generation,
            queued_by = "actor_begin_play",
        })
    end
    HAnimeDetector.direct_actor_queue_succeeded = #items > 0
    if #items > 0 then
        HAnimeDetector.transition_review_requested = true
    end
    return #items
end

function HAnimeDetector.observe_montage_play(anim_instance, montage)
    local component, full_name = ComponentRegistry.observe_montage_play(anim_instance, montage)
    HAnimeDetector.transition_review_requested = true
    return component, full_name
end

function HAnimeDetector.observe_montage_stop(anim_instance, montage)
    ComponentRegistry.observe_montage_stop(anim_instance, montage)
    HAnimeDetector.transition_review_requested = true
end

return HAnimeDetector
