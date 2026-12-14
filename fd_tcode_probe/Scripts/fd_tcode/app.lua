local Config = require("fd_tcode.config")
local HAnimeManagerEventProbe = require("fd_tcode.core.hanime_manager_event_probe")
local HAnimeRuntime = require("fd_tcode.core.hanime_runtime")
local HotReload = require("fd_tcode.core.hot_reload")
local LocalPlayerActionGate = require("fd_tcode.core.local_player_action_gate")
local Log = require("fd_tcode.core.log")
local ProfileStore = require("fd_tcode.core.profile_store")

local App = {
    reloading = false,
}

-- Keep this list dependency-ordered. Modules that are not loaded are skipped,
-- so the same list can be shared by Demo and Playtest runtime packages.
local MAIN_RELOAD_MODULES = {
    "fd_tcode.config",
    "fd_tcode.core.log",
    "fd_tcode.core.safe",
    "fd_tcode.core.sample_clock",
    "fd_tcode.core.hscene",
    "fd_tcode.core.pose_resolver",
    "fd_tcode.core.diagnostics",
    "fd_tcode.core.profile_store",

    "fd_tcode.data.hanime_identity_data",
    "fd_tcode.data.ada_hanime_identity_data",
    "fd_tcode.data.update_2026_08_28_hanime_identity_data",
    "fd_tcode.data.playtest_ue57_playable_hanime_identity_data",
    "fd_tcode.data.demo_hanime_identity_data",
    "fd_tcode.data.demo_hanime_table_row_data",
    "fd_tcode.data.demo_nonhuman_calibration_data",
    "fd_tcode.data.demo_static_formal_profile_data",
    "fd_tcode.data.nonhuman_direct_output_profile_data",
    "fd_tcode.data.contact_reference_rig_catalog",
    "fd_tcode.data.nonhuman_component_binding_data",
    "fd_tcode.data.target_frame_catalog",
    "fd_tcode.data.body_plane_catalog",
    "fd_tcode.data.playtest_anim_blueprint_class_data",
    "fd_tcode.data.female_female_direct_l0_profile_data",
    "fd_tcode.data.female_female_provisional_profile_data",
    "fd_tcode.data.nonhuman_static_formal_profile_data",
    "fd_tcode.data.sylph_direct_l0_profile_data",
    "fd_tcode.data.driven_pose_catalog",

    "fd_tcode.core.hanime_identity_catalog",
    "fd_tcode.core.skeleton_catalog",
    "fd_tcode.core.hanime_component_registry",
    "fd_tcode.core.hanime_hsystem_state",
    "fd_tcode.core.hanime_identity_resolver",
    "fd_tcode.core.hanime_motion_contract",
    "fd_tcode.core.all_contact_contract",
    "fd_tcode.core.experiment_binding",
    "fd_tcode.core.generic_hanime_probe",
    "fd_tcode.core.hanime_detector",
    "fd_tcode.core.local_player_action_gate",
    "fd_tcode.core.skeleton_stream",
    "fd_tcode.core.hanime_runtime",
    "fd_tcode.core.runtime",
}

local PrecisionCapture = nil

local function traceback(message)
    if debug ~= nil and type(debug.traceback) == "function" then
        return debug.traceback(tostring(message), 2)
    end
    return tostring(message)
end

local function load_precision_capture()
    if Config.precision_capture_enabled ~= true then
        return nil
    end
    if PrecisionCapture ~= nil then
        return PrecisionCapture
    end
    local ok, module = pcall(require, "fd_tcode.core.precision_capture")
    if not ok or type(module) ~= "table" then
        Log.warn("precision capture module is not included in this runtime package")
        return nil
    end
    PrecisionCapture = module
    return PrecisionCapture
end

local function register_hanime_events()
    -- Do not retain participant UObjects across world transitions. UE 5.7 can
    -- destroy menu/preview components before the next delayed Lua tick, and a
    -- later reflected call on one of those wrappers can crash inside
    -- UObject::IsA before Lua pcall gets a chance to handle it.
    local world_ok, world_error = pcall(function()
        NotifyOnNewObject("/Script/Engine.World", function()
            HAnimeManagerEventProbe.try_register()
            LocalPlayerActionGate.world_changed()
            HAnimeRuntime.world_changed()
        end)
    end)
    if not world_ok then
        Log.warn("World transition notification unavailable: " .. tostring(world_error))
    end

    -- The normal UE 5.7 path never subscribes to every skeletal component:
    -- some construction notifications carry a pointer that is stale before
    -- Lua can wrap it. Precision capture is explicitly opt-in and isolated.
    local precision_capture = load_precision_capture()
    if precision_capture ~= nil then
        local created_ok, created_error = pcall(function()
            NotifyOnNewObject("/Script/Engine.SkeletalMeshComponent", function(component)
                precision_capture.queue_component(component)
            end)
        end)
        if not created_ok then
            Log.warn("SkeletalMeshComponent event unavailable: " .. tostring(created_error))
        end
    end
end

local function stable_reload_callback()
    local handler = _G.FD_TCODE_RELOAD_HANDLER
    if type(handler) ~= "function" then
        Log.error("F10 hot reload has no active handler")
        return
    end
    local ok, message = xpcall(handler, traceback)
    if not ok then
        Log.error("F10 hot reload failed: " .. tostring(message))
    end
end

local function register_keys()
    if not _G.FD_TCODE_F6_REGISTERED then
        RegisterKeyBind(Config.keys.toggle_runtime, function()
            ExecuteInGameThread(function()
                Log.warn("F6 runtime reflection diagnostics are disabled on UE 5.7")
            end)
        end)
        _G.FD_TCODE_F6_REGISTERED = true
    end
    if not _G.FD_TCODE_F10_REGISTERED then
        RegisterKeyBind(Key.F10, stable_reload_callback)
        _G.FD_TCODE_F10_REGISTERED = true
    end
end

local function restart_runtime(initial_action_active, discover_now)
    local ok, message = xpcall(function()
        HAnimeManagerEventProbe.start()
        LocalPlayerActionGate.start(HAnimeRuntime.local_action_changed, initial_action_active)
        HAnimeRuntime.start({
            discover_now = discover_now == true,
            preserve_detector_cache = true,
        })
    end, traceback)
    if not ok then
        Log.error("runtime restart failed: " .. tostring(message))
    end
    return ok
end

function App.reload_main()
    if App.reloading then
        Log.warn("F10 hot reload ignored: another reload is in progress")
        return false
    end
    App.reloading = true
    local initial_action_active = type(LocalPlayerActionGate.is_active) == "function"
        and LocalPlayerActionGate.is_active()
        or false
    HAnimeRuntime.stop({ reason = "main-hot-reload" })

    local reloaded, report, reload_error = HotReload.reload_modules(MAIN_RELOAD_MODULES)
    if not reloaded then
        restart_runtime(initial_action_active, true)
        App.reloading = false
        Log.error("main Lua hot reload failed; previous modules restored: " .. tostring(reload_error))
        return false
    end

    local rules_ok = ProfileStore.reload()
    local restarted = restart_runtime(initial_action_active, true)
    App.reloading = false
    if not restarted then
        return false
    end

    Log.info(string.format(
        "main Lua hot reload complete generation=%d modules=%d skipped=%d rules=%s",
        tonumber(report.generation or 0),
        tonumber(report.reloaded or 0),
        tonumber(report.skipped or 0),
        tostring(rules_ok)
    ))
    return true
end

function App.start()
    _G.FD_TCODE_RELOAD_HANDLER = App.reload_main
    ProfileStore.reload()
    register_keys()
    register_hanime_events()
    restart_runtime(false, false)
    if PrecisionCapture ~= nil then
        PrecisionCapture.start()
    end
    Log.info(string.format("version=%s loaded", Config.version))
    Log.info("SIMULATION ONLY / DEVICE DISABLED")
    Log.info("F6 diagnostics | F7 reserved | F10 main runtime hot reload")
    Log.info(string.format(
        "HAnime identity watcher active at %.1f Hz; local-player action gate enabled",
        1000 / Config.hanime_poll_interval_ms
    ))
end

return App