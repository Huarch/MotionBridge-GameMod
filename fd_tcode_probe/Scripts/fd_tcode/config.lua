local function normalize_path(value)
    local path = tostring(value or "")
    path = string.gsub(path, "\\", "/")
    path = string.gsub(path, "/+$", "")
    return path
end

local function resolve_runtime_dir()
    local exact_dir = normalize_path(os.getenv("FD_TCODE_RUNTIME_DIR"))
    if exact_dir ~= "" then
        return exact_dir
    end

    local games_dir = normalize_path(os.getenv("F8STUDIO_GAMES_DIR"))
    if games_dir == "" then
        local user_profile = normalize_path(os.getenv("USERPROFILE"))
        if user_profile == "" then
            user_profile = "."
        end
        games_dir = user_profile .. "/.f8/studio/games"
    end
    return games_dir .. "/fallen-doll/runtime"
end

local runtime_dir = resolve_runtime_dir()

local local_ok, edition_local = pcall(require, "fd_tcode.edition_local")
if not local_ok or type(edition_local) ~= "table" then
    edition_local = {}
end
local local_edition = tostring(edition_local.edition or "")
local environment_edition = tostring(os.getenv("FD_TCODE_GAME_EDITION") or "")
local game_edition = local_edition ~= "" and local_edition or environment_edition
local anim_blueprint_class_data = require("fd_tcode.data.playtest_anim_blueprint_class_data")

return {
    name = "FD-TCode",
    version = "1.1.0",
    skeleton_sample_interval_ms = 20,
    all_contact_sampling_enabled = true,
    skeleton_transport_mode = os.getenv("FD_TCODE_SPOOL_FILE") == "1" and "file" or "pipe",
    skeleton_pipe_path = [[\\.\pipe\MotionBridge.SkeletonStream.v1]],
    skeleton_spool_flush_interval_frames = 1,
    skeleton_log_interval_frames = 500,
    motion_debug_enabled = false,
    motion_debug_max_bones = 32,
    hanime_poll_interval_ms = 250,
    skeleton_sample_limit = 0,
    skeleton_discovery_retry_ms = 500,
    hanime_anim_blueprint_classes = anim_blueprint_class_data.by_class,
    skeleton_spool_path = runtime_dir .. "/fd-skeleton.ndjson",
    skeleton_spool_max_bytes = 256 * 1024 * 1024,
    skeleton_spool_idle_rotate_bytes = 16 * 1024 * 1024,
    game_edition = game_edition,
    runtime_variant = tostring(edition_local.runtime_variant or "standard"),
    edition_local_source = tostring(edition_local.source or "<unknown>"),

    keys = {
        toggle_runtime = Key.F6,
    },
}
