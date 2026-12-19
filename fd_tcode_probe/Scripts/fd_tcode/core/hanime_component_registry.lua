-- Event-driven cache of HAnime participant components.
--
-- Components are queued by character BeginPlay or explicit recovery and
-- revalidated before use; no global FindAllOf scan runs on the hot path.

local Safe = require("fd_tcode.core.safe")
local SkeletonCatalog = require("fd_tcode.core.skeleton_catalog")

local Registry = {
    components = {},
    metadata = {},
    pending = {},
    pending_hints = {},
}

local function sort_components()
    table.sort(Registry.components, function(a, b)
        return (Safe.object_name(a) or "") < (Safe.object_name(b) or "")
    end)
end

local function current_anim_class(component)
    if not Safe.is_object(component) then
        return nil
    end
    local anim_ok, anim_instance = pcall(function()
        return component:GetAnimInstance()
    end)
    if not anim_ok or not Safe.is_object(anim_instance) then
        return nil
    end
    return Safe.class_name(anim_instance)
end

local function component_metadata(component, role, entry, evidence, previous, hint)
    local owner = Safe.outer(component)
    return {
        role = role,
        entry = entry,
        name = Safe.object_name(component),
        evidence = evidence,
        owner_name = Safe.object_name(owner),
        anim_class = current_anim_class(component),
        actor_generation = tonumber((hint or {}).actor_generation)
            or tonumber((previous or {}).actor_generation)
            or 0,
        queued_by = tostring((hint or {}).queued_by or (previous or {}).queued_by or "discovery"),
    }
end

local function merge_pending()
    if #Registry.pending == 0 then
        return
    end
    local pending = Registry.pending
    Registry.pending = {}
    local seen = {}
    local components_by_name = {}
    for _, component in ipairs(Registry.components) do
        local name = Safe.object_name(component)
        if name ~= nil then
            seen[name] = true
            components_by_name[name] = component
        end
    end
    for _, component in ipairs(pending) do
        local hint = Registry.pending_hints[component]
        Registry.pending_hints[component] = nil
        if Safe.is_object(component) then
            local role, entry, evidence = SkeletonCatalog.match_component(component)
            local name = Safe.object_name(component)
            if entry ~= nil and name ~= nil and SkeletonCatalog.is_primary_component(component, entry) then
                local existing = components_by_name[name]
                if existing ~= nil then
                    Registry.metadata[existing] = component_metadata(
                        existing,
                        role,
                        entry,
                        evidence,
                        Registry.metadata[existing],
                        hint
                    )
                elseif not seen[name] then
                    seen[name] = true
                    components_by_name[name] = component
                    table.insert(Registry.components, component)
                    Registry.metadata[component] = component_metadata(
                        component, role, entry, evidence, nil, hint
                    )
                end
            end
        end
    end
    sort_components()
end

function Registry.ensure()
    merge_pending()
    if #Registry.components == 0 then
        return true, nil
    end

    local live_components = {}
    local live_metadata = {}
    for _, component in ipairs(Registry.components) do
        if Safe.is_object(component) then
            table.insert(live_components, component)
            live_metadata[component] = Registry.metadata[component]
        end
    end
    Registry.components = live_components
    Registry.metadata = live_metadata
    return true, nil
end

function Registry.items()
    return Registry.components
end

function Registry.info(component)
    return Registry.metadata[component]
end

function Registry.queue(component, hint)
    if Safe.is_object(component) then
        table.insert(Registry.pending, component)
        if type(hint) == "table" then
            Registry.pending_hints[component] = hint
        end
    end
end

function Registry.clear()
    Registry.components = {}
    Registry.metadata = {}
    Registry.pending = {}
    Registry.pending_hints = {}
end

return Registry
