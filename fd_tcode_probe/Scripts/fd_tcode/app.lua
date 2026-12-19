local Config = require("fd_tcode.config")
local HAnimeDetector = require("fd_tcode.core.hanime_detector")
local HAnimeStreamGate = require("fd_tcode.core.hanime_stream_gate")
local Log = require("fd_tcode.core.log")
local Safe = require("fd_tcode.core.safe")

local App = {}

local function register_hanime_events()
    local world_ok, world_error = pcall(function()
        NotifyOnNewObject("/Script/Engine.World", function()
            HAnimeDetector.clear_cache()
            HAnimeStreamGate.notify_hanime_event()
        end)
    end)
    if not world_ok then
        Log.warn("World cache boundary unavailable: " .. tostring(world_error))
    end

    local created_ok, created_error = pcall(function()
        NotifyOnNewObject("/Script/Engine.SkeletalMeshComponent", function(component)
            HAnimeDetector.queue_component(component)
            HAnimeStreamGate.notify_hanime_event()
        end)
    end)
    if not created_ok then
        Log.warn("SkeletalMeshComponent event unavailable: " .. tostring(created_error))
    end

    local montage_ok, montage_error = pcall(function()
        RegisterHook("/Script/Engine.AnimInstance:Montage_Play", function(self)
            local instance_ok, instance = pcall(function()
                return self:get()
            end)
            if instance_ok and Safe.is_object(instance) then
                local component_ok, component = pcall(function()
                    return instance:GetOwningComponent()
                end)
                if component_ok and component ~= nil then
                    HAnimeDetector.queue_component(component)
                end
            end
            HAnimeStreamGate.notify_hanime_event()
        end)
    end)
    if not montage_ok then
        Log.warn("Montage_Play event unavailable: " .. tostring(montage_error))
    end
end

function App.start()
    register_hanime_events()
    HAnimeStreamGate.start()
    Log.info(string.format("version=%s loaded", Config.version))
    Log.info("SIMULATION ONLY / DEVICE DISABLED")
    Log.info(string.format(
        "HAnime gate armed at %.1f Hz; bones sample at %.1f Hz during active experiments",
        1000 / Config.hanime_poll_interval_ms,
        1000 / Config.skeleton_sample_interval_ms
    ))
end

return App
