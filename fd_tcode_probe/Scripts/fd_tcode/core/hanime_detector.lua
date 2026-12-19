local ComponentRegistry = require("fd_tcode.core.hanime_component_registry")
local ExperimentBinding = require("fd_tcode.core.experiment_binding")

local HAnimeDetector = {
    active = nil,
}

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
        scene_state = {},
    }
end

function HAnimeDetector.sample()
    local identity, reason, state = ExperimentBinding.sample(ComponentRegistry)
    HAnimeDetector.active = identity
    return status(identity and "active" or state or "waiting", identity ~= nil, reason)
end

function HAnimeDetector.clear_cache()
    ExperimentBinding.clear()
    ComponentRegistry.clear()
    HAnimeDetector.active = nil
end

function HAnimeDetector.queue_component(component)
    ComponentRegistry.queue(component)
end

return HAnimeDetector
