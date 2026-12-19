local Config = require("fd_tcode.config")
local HAnimeRuntime = require("fd_tcode.core.hanime_runtime")
local HotReload = require("fd_tcode.core.hot_reload")
local LocalPlayerActionGate = require("fd_tcode.core.local_player_action_gate")
local Log = require("fd_tcode.core.log")

local App = {
    reloading = false,
}

-- Dependency-ordered module list for Playtest main runtime hot reload.
local MAIN_RELOAD_MODULES = {
    "fd_tcode.config",
    "fd_tcode.core.log",
    "fd_tcode.core.safe",
    "fd_tcode.core.sample_clock",

    "fd_tcode.data.contact_reference_rig_catalog",
    "fd_tcode.data.nonhuman_component_binding_data",
    "fd_tcode.data.target_frame_catalog",
    "fd_tcode.data.body_plane_catalog",
    "fd_tcode.data.playtest_anim_blueprint_class_data",
    "fd_tcode.data.driven_pose_catalog",

    "fd_tcode.core.skeleton_catalog",
    "fd_tcode.core.hanime_component_registry",
    "fd_tcode.core.all_contact_contract",
    "fd_tcode.core.hanime_motion_contract",
    "fd_tcode.core.experiment_binding",
    "fd_tcode.core.generic_hanime_probe",
    "fd_tcode.core.hanime_detector",
    "fd_tcode.core.local_player_action_gate",
    "fd_tcode.core.skeleton_stream",
    "fd_tcode.core.hanime_runtime",
}

local function traceback(message)
    if debug ~= nil and type(debug.traceback) == "function" then
        return debug.traceback(tostring(message), 2)
    end
    return tostring(message)
end

local RELOAD_WATCH_INTERVAL_MS = 1500

local function resolve_scripts_directory()
    if debug == nil or type(debug.getinfo) ~= "function" then
        return nil
    end
    local info = debug.getinfo(1, "S")
    local source = info and info.source or ""
    if string.sub(source, 1, 1) ~= "@" then
        return nil
    end
    local normalized = string.gsub(string.sub(source, 2), "\\", "/")
    return string.match(normalized, "^(.+/)fd_tcode/app%.lua$")
end

local function read_reload_trigger(path)
    if type(path) ~= "string" or path == "" then
        return ""
    end
    local handle = io.open(path, "rb")
    if not handle then
        return ""
    end
    local content = handle:read(128) or ""
    handle:close()
    return string.match(content, "^%s*(.-)%s*$") or ""
end

local function stable_world_changed_callback()
    local handler = _G.FD_TCODE_WORLD_CHANGED_HANDLER
    if type(handler) ~= "function" then
        return
    end
    local ok, message = xpcall(handler, traceback)
    if not ok then
        Log.warn("World transition handler failed: " .. tostring(message))
    end
end

local function register_hanime_events()
    _G.FD_TCODE_WORLD_CHANGED_HANDLER = function()
        LocalPlayerActionGate.world_changed()
        HAnimeRuntime.world_changed()
    end
    if _G.FD_TCODE_WORLD_NOTIFY_REGISTERED then
        return
    end
    local world_ok, world_error = pcall(function()
        NotifyOnNewObject("/Script/Engine.World", stable_world_changed_callback)
    end)
    if world_ok then
        _G.FD_TCODE_WORLD_NOTIFY_REGISTERED = true
    else
        Log.warn("World transition notification unavailable: " .. tostring(world_error))
    end
end

local function stable_reload_callback(reason)
    local handler = _G.FD_TCODE_RELOAD_HANDLER
    if type(handler) ~= "function" then
        Log.error("hot reload has no active handler")
        return
    end
    local trigger_reason = type(reason) == "string" and reason ~= "" and reason or "F10"
    local ok, message = xpcall(function()
        return handler(trigger_reason)
    end, traceback)
    if not ok then
        Log.error("hot reload failed (" .. trigger_reason .. "): " .. tostring(message))
    end
end

local function register_reload_trigger_watcher()
    local scripts_dir = resolve_scripts_directory()
    if type(scripts_dir) ~= "string" or scripts_dir == "" then
        return
    end
    local trigger_path = scripts_dir .. "reload-trigger.txt"
    _G.FD_TCODE_RELOAD_TRIGGER_PATH = trigger_path
    if _G.FD_TCODE_RELOAD_TRIGGER_TOKEN == nil then
        _G.FD_TCODE_RELOAD_TRIGGER_TOKEN = read_reload_trigger(trigger_path)
    end
    if _G.FD_TCODE_RELOAD_WATCHER_STARTED then
        return
    end
    if type(LoopAsync) ~= "function" then
        return
    end
    _G.FD_TCODE_RELOAD_WATCHER_STARTED = true
    LoopAsync(RELOAD_WATCH_INTERVAL_MS, function()
        local path = _G.FD_TCODE_RELOAD_TRIGGER_PATH
        local token = read_reload_trigger(path)
        if token ~= "" and token ~= _G.FD_TCODE_RELOAD_TRIGGER_TOKEN then
            _G.FD_TCODE_RELOAD_TRIGGER_TOKEN = token
            if type(ExecuteInGameThread) == "function" then
                ExecuteInGameThread(function()
                    stable_reload_callback("reload-trigger")
                end)
            else
                stable_reload_callback("reload-trigger")
            end
        end
        return false
    end)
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

function App.reload_main(reason)
    local trigger_reason = type(reason) == "string" and reason ~= "" and reason or "F10"
    if App.reloading then
        Log.warn("hot reload ignored (" .. trigger_reason .. "): another reload is in progress")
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
        Log.error("main Lua hot reload failed (" .. trigger_reason .. "); previous modules restored: " .. tostring(reload_error))
        return false
    end

    local restarted = restart_runtime(initial_action_active, true)
    App.reloading = false
    if not restarted then
        return false
    end

    Log.info(string.format(
        "main Lua hot reload complete reason=%s generation=%d modules=%d skipped=%d",
        trigger_reason,
        tonumber(report.generation or 0),
        tonumber(report.reloaded or 0),
        tonumber(report.skipped or 0)
    ))
    return true
end

function App.start()
    _G.FD_TCODE_RELOAD_HANDLER = App.reload_main
    register_keys()
    register_hanime_events()
    register_reload_trigger_watcher()
    restart_runtime(false, false)
    Log.info(string.format("version=%s loaded", Config.version))
    Log.info("SIMULATION ONLY / DEVICE DISABLED")
    Log.info("F6 diagnostics | F7 reserved | F10 / reload-trigger.txt main runtime hot reload")
    Log.info(string.format(
        "HAnime identity watcher active at %.1f Hz; local-player action gate enabled",
        1000 / Config.hanime_poll_interval_ms
    ))
end

return App
