local Config = require("fd_tcode.config")
local GenericHAnimeProbe = require("fd_tcode.core.generic_hanime_probe")
local HAnimeDetector = require("fd_tcode.core.hanime_detector")
local Log = require("fd_tcode.core.log")
local sample_clock_ok, SampleClock = pcall(require, "fd_tcode.core.sample_clock")

local SkeletonStream = {
    running = false,
    loop_handle = nil,
    sequence = 0,
    frame_sequence = 0,
    session_id = "",
    sample_count = 0,
    attempt_count = 0,
    timestamp_base_ms = 0,
    spool = nil,
    spool_bytes_written = 0,
    rotation_pending = false,
    last_hanime_state_key = nil,
    was_hanime_active = false,
    active_hanime_id = nil,
    cached_hanime = nil,
    samples_until_hanime_poll = 0,
    samples_until_spool_retry = 0,
    spool_retry_count = 0,
    samples_since_flush = 0,
    generation = 0,
    flush_interval_supported = true,
}

local exporter_version = "fd-tcode-lua-" .. tostring(Config.version)

local function json_escape(value)
    local text = tostring(value or "")
    text = string.gsub(text, "\\", "\\\\")
    text = string.gsub(text, '"', '\\"')
    text = string.gsub(text, "\r", "\\r")
    text = string.gsub(text, "\n", "\\n")
    text = string.gsub(text, "[%z\1-\31]", function(char)
        return string.format("\\u%04x", string.byte(char))
    end)
    return text
end

local function string_array_json(values)
    local entries = {}
    for _, value in ipairs(values or {}) do
        table.insert(entries, '"' .. json_escape(value) .. '"')
    end
    return "[" .. table.concat(entries, ",") .. "]"
end

local function bone_json(name, bone)
    local p = bone.position
    local q = bone.rotation
    local encoded = string.format(
        '{"name":"%s","pos":[%.6f,%.6f,%.6f],"rot":[%.7f,%.7f,%.7f,%.7f]}',
        json_escape(name),
        p[1] * 0.01,
        p[2] * 0.01,
        p[3] * 0.01,
        q[4],
        q[1],
        q[2],
        q[3]
    )
    if bone.scale then
        encoded = string.sub(encoded, 1, -2) .. string.format(',"scale":[%.7f,%.7f,%.7f]}',
            bone.scale[1], bone.scale[2], bone.scale[3])
    end
    return encoded
end

local function target_frames_json(frames)
    local entries = {}
    for _, frame in ipairs(frames or {}) do
        local encoded = string.format(
            '{"mode":"%s","translationMode":"%s","contactSemantic":"%s","sourceBone":"%s","originBone":"%s","forwardBone":"%s","leftBone":"%s","rightBone":"%s","orientationOriginBone":"%s","orientationBone":"%s","orientationUpAxis":"%s","orientationRightAxis":"%s","secondaryOriginBone":"%s","originMode":"%s","orientationLeftBone":"%s","orientationRightBone":"%s","contactInteriorBone":"%s"}',
            json_escape(frame.mode), json_escape(frame.translationMode), json_escape(frame.contactSemantic),
            json_escape(frame.sourceBone), json_escape(frame.originBone), json_escape(frame.forwardBone),
            json_escape(frame.leftBone), json_escape(frame.rightBone), json_escape(frame.orientationOriginBone),
            json_escape(frame.orientationBone), json_escape(frame.orientationUpAxis), json_escape(frame.orientationRightAxis),
            json_escape(frame.secondaryOriginBone), json_escape(frame.originMode),
            json_escape(frame.orientationLeftBone), json_escape(frame.orientationRightBone), json_escape(frame.contactInteriorBone)
        )
        if frame.mode == "hand_surface" and type(frame.contactSegments) == "table" then
            local segments = {}
            for _, segment in ipairs(frame.contactSegments) do
                segments[#segments + 1] = string_array_json(segment)
            end
            encoded = string.sub(encoded, 1, -2) .. ',"contactSegments":[' .. table.concat(segments, ",") .. ']}'
        end
        if type(frame.originOffsetMeters) == "table" then
            local offset = frame.originOffsetMeters
            encoded = string.sub(encoded, 1, -2) .. string.format(',"originOffsetMeters":[%.6f,%.6f,%.6f]}', offset[1], offset[2], offset[3])
        end
        if frame.mode == "point" then
            encoded = string.format('{"mode":"point","sourceBone":"%s","originBone":"%s","contactSemantic":"%s"}',
                json_escape(frame.sourceBone),json_escape(frame.originBone),json_escape(frame.contactSemantic))
        end
        if type(frame.l0MinMeters) == "number" and type(frame.l0MaxMeters) == "number" then
            encoded = string.sub(encoded, 1, -2) .. string.format(
                ',"l0MinMeters":%.6f,"l0MaxMeters":%.6f}', frame.l0MinMeters, frame.l0MaxMeters)
        end
        table.insert(entries, encoded)
    end
    return "[" .. table.concat(entries, ",") .. "]"
end

local function contact_pairs_json(values)
    local entries = {}
    for _, pair in ipairs(values or {}) do
        local reference = pair.reference or {}
        local target = pair.target or {}
        table.insert(entries, string.format(
            '{"id":"%s","reference":{"participantSlot":"%s"},"target":{"participantTag":"%s","catalogId":"%s","semantic":"%s","bone":"%s"}}',
            json_escape(pair.id),
            json_escape(reference.participantSlot),
            json_escape(target.participantTag),
            json_escape(target.catalogId),
            json_escape(target.semantic),
            json_escape(target.bone)
        ))
    end
    return "[" .. table.concat(entries, ",") .. "]"
end

local function direct_geometry_json(geometry)
    if type(geometry) ~= "table" then
        return "null"
    end
    local basis = geometry.targetBasis or {}
    local fallback = geometry.axisFallback
    local plane = geometry.referencePlane or {}
    local fallback_json = "null"
    if type(fallback) == "table" then
        fallback_json = string.format(
            '{"mode":"%s","lengthCm":%.9f,"evidence":"%s"}',
            json_escape(fallback.mode),
            tonumber(fallback.lengthCm or 0.0),
            json_escape(fallback.evidence)
        )
    end
    local encoded = string.format(
        '{"source":"%s","deviceOutput":"%s","referenceOriginBone":"%s","referenceDirectionBone":"%s","referenceTipBone":"%s","referenceSupportBone":"%s","referencePlane":{"mode":"%s","centerBone":"%s","forwardBone":"%s","leftBone":"%s","rightBone":"%s"},"l0Normalization":"%s","l0MinMeters":%.6f,"l0MaxMeters":%.6f,"l0Inverted":%s,"targetSemantic":"%s","targetBasis":{"up":"%s","right":"%s"},"outputAxes":%s,"axisFallback":%s}',
        json_escape(geometry.source),
        json_escape(geometry.deviceOutput),
        json_escape(geometry.referenceOriginBone),
        json_escape(geometry.referenceDirectionBone),
        json_escape(geometry.referenceTipBone),
        json_escape(geometry.referenceSupportBone),
        json_escape(plane.mode),
        json_escape(plane.centerBone),
        json_escape(plane.forwardBone),
        json_escape(plane.leftBone),
        json_escape(plane.rightBone),
        json_escape(geometry.l0Normalization),
        tonumber(geometry.l0MinMeters or 0.0),
        tonumber(geometry.l0MaxMeters or 0.0),
        geometry.l0Inverted == true and "true" or "false",
        json_escape(geometry.targetSemantic),
        json_escape(basis.up),
        json_escape(basis.right),
        string_array_json(geometry.outputAxes),
        fallback_json
    )
    for _, field in ipairs({"referenceTipOffsetMeters", "referenceTipPositionMeters"}) do
        local value = geometry[field]
        if value then
            encoded = string.sub(encoded, 1, -2) .. string.format(',"%s":[%.9f,%.9f,%.9f]}',
                field, value[1], value[2], value[3])
        end
    end
    if type(geometry.referenceId) == "string" and geometry.referenceId ~= "" then
        encoded = string.sub(encoded, 1, -2) .. string.format(',"referenceId":"%s"}', json_escape(geometry.referenceId))
    end
    if type(geometry.referenceChainBones) == "table" and #geometry.referenceChainBones >= 2 then
        encoded = string.sub(encoded, 1, -2) .. ',"referenceChainBones":' .. string_array_json(geometry.referenceChainBones) .. '}'
    end
    for _, field in ipairs({"referenceRadiusMeters", "referenceAxialSpanMeters", "referenceLateralSpanMeters"}) do
        local value = geometry[field]
        if type(value) == "number" and value > 0 then
            encoded = string.sub(encoded, 1, -2) .. string.format(',"%s":%.6f}', field, value)
        end
    end
    return encoded
end

local function trailer_json(participant, sample)
    local identity = sample.hanime_identity or {}
    local trailer = string.format(
        '{"profileId":"fallen-doll","poseId":"%s","poseStatus":"%s","hanimeActive":true,"hanimeId":"%s","hanimeAsset":"%s","hanimeCategory":"%s","hanimePhase":"%s","hanimeState":"%s","recognitionSource":"%s","bindingGeneration":%d,"role":"%s","roleIndex":%d,"characterRole":"%s","catalogId":"%s","participantTag":"%s","participantSlot":"%s","participantPriority":%d,"component":"%s","componentMatchMethod":"%s","preferredBones":%s,"contactBones":%s,"contactPairs":%s,"targetFrames":%s,"motionContractKind":"%s","motionContractSource":"%s","directGeometry":%s,"streamMode":"functional-contact-bones","exporterVersion":"%s"}',
        json_escape(sample.matched_pose or ""),
        json_escape(sample.matched_pose_status or "unmapped"),
        json_escape(identity.hanime_id or ""),
        json_escape(identity.asset or ""),
        json_escape(identity.category or "other"),
        json_escape(identity.phase or "normal"),
        json_escape(sample.hanime_state or "active"),
        json_escape(identity.recognition_source or ""),
        tonumber(sample.binding_generation or 0),
        json_escape(participant.role),
        tonumber(participant.role_index or 0),
        json_escape(participant.catalog_role),
        json_escape(participant.catalog),
        json_escape(participant.participant_tag),
        json_escape(participant.participant_slot),
        tonumber(participant.participant_priority or 0),
        json_escape(participant.component_name),
        json_escape(participant.component_match_method),
        string_array_json(participant.preferred_bone_names),
        string_array_json(participant.contact_bone_names),
        contact_pairs_json(participant.contact_pairs),
        target_frames_json(participant.target_frames),
        json_escape(participant.motion_contract_kind),
        json_escape(participant.motion_contract_source),
        direct_geometry_json(participant.direct_geometry),
        json_escape(exporter_version)
    )
    if participant.all_contacts then
        local experiment = identity.experiment or {}
        if experiment.AnimID ~= nil or experiment.AnimName ~= nil then
            local fields = {}
            for _, key in ipairs({"AnimID", "AnimName"}) do
                local value = experiment[key]
                if value ~= nil then
                    local encoded = type(value) == "number" and tostring(value) or ('"' .. json_escape(value) .. '"')
                    fields[#fields + 1] = '"' .. key .. '":' .. encoded
                end
            end
            trailer = string.sub(trailer, 1, -2) .. ',"experiment":{' .. table.concat(fields, ",") .. '}}'
        end
        local frames = {}
        for _, frame in ipairs(participant.reference_frames or {}) do frames[#frames + 1] = direct_geometry_json(frame) end
        trailer = string.sub(trailer, 1, -2) .. ',"contactSelection":"all","referenceFrames":['
            .. table.concat(frames, ",") .. ']}'
    end
    if participant.all_contacts and type(participant.driven_pose) == "table" then
        local pose = participant.driven_pose
        trailer = string.sub(trailer, 1, -2) .. string.format(
            ',"drivenPose":{"rootBone":"%s","targetBone":"%s","upAxis":"%s","rightAxis":"%s"}}',
            json_escape(pose.rootBone),json_escape(pose.targetBone),json_escape(pose.upAxis),json_escape(pose.rightAxis))
    end
    return trailer
end

local function timing_json(frame)
    local value = string.format(',"nominalIntervalUs":%d', frame.nominal_interval_us)
    if frame.capture_us ~= nil then
        value = value .. string.format(',"captureMonotonicUs":%d,"captureClockKind":"%s"',
            frame.capture_us, json_escape(frame.capture_clock_kind))
    end
    return value
end

local function packet_json(participant, timestamp_ms, entries, sample, frame, frame_index)
    return string.format(
        '{"type":"skeleton_binary","modelName":"%s","stableKey":"%s","timestampMs":%d,"sessionId":"%s","frameSequence":%d,"sampleUnixMs":%d,"clockKind":"wall_seconds","frameParticipantCount":%d,"frameIndex":%d,"schema":"fallen-doll-ue-world-v1","boneCount":%d,"bones":[%s],"trailer":%s%s}',
        json_escape(participant.model_name),
        json_escape(participant.stable_key),
        timestamp_ms,
        json_escape(SkeletonStream.session_id),
        frame.sequence,
        frame.sample_unix_ms,
        frame.participant_count,
        frame_index,
        #entries,
        table.concat(entries, ","),
        trailer_json(participant, sample), timing_json(frame)
    )
end

local function write_packet(line)
    if SkeletonStream.spool == nil then
        return false
    end
    local ok, result = pcall(function()
        return SkeletonStream.spool:write(line, "\n")
    end)
    if ok and result ~= nil then
        SkeletonStream.spool_bytes_written = SkeletonStream.spool_bytes_written + #line + 1
        return true
    end
    return false
end

local function ensure_parent_directory(file_path)
    local parent = tostring(file_path or ""):match("^(.*)/[^/]+$")
    if parent == nil or parent == "" then
        return true
    end
    if parent:find('[\r\n"]') ~= nil then
        return false, "runtime directory contains unsupported characters"
    end
    if os == nil or type(os.execute) ~= "function" then
        return false, "os.execute is unavailable"
    end
    os.execute('mkdir "' .. parent .. '" >nul 2>&1')
    return true
end

local function new_session()
    _G.FD_TCODE_STREAM_SESSION_GENERATION = tonumber(_G.FD_TCODE_STREAM_SESSION_GENERATION or 0) + 1
    SkeletonStream.session_id = string.format("%d-%d-%d", os.time(),
        math.floor(os.clock() * 1000000), _G.FD_TCODE_STREAM_SESSION_GENERATION)
    SkeletonStream.frame_sequence = 0
end

local function is_pipe_transport()
    return Config.skeleton_transport_mode ~= "file"
end

local function active_output_path()
    return is_pipe_transport() and tostring(Config.skeleton_pipe_path or [[\\.\pipe\MotionBridge.SkeletonStream.v1]])
        or tostring(Config.skeleton_spool_path or "")
end

local function open_spool(preserve_session)
    local target_path = active_output_path()
    local spool, spool_error
    if is_pipe_transport() then
        spool, spool_error = io.open(target_path, "wb")
    else
        local directory_ok, directory_error = ensure_parent_directory(target_path)
        if not directory_ok then
            return false, directory_error
        end
        spool, spool_error = io.open(target_path, "w")
    end
    if spool == nil then
        return false, spool_error
    end
    SkeletonStream.spool = spool
    SkeletonStream.spool_bytes_written = 0
    if not preserve_session or SkeletonStream.session_id == nil or SkeletonStream.session_id == "" then
        new_session()
    end
    SkeletonStream.samples_since_flush = 0
    SkeletonStream.spool_retry_count = 0
    SkeletonStream.samples_until_spool_retry = 0
    Log.info(string.format(
        "skeleton sampling enabled transport=%s interval=%dms limit=%s output=%s",
        is_pipe_transport() and "pipe" or "file",
        Config.skeleton_sample_interval_ms,
        Config.skeleton_sample_limit > 0 and tostring(Config.skeleton_sample_limit) or "continuous",
        target_path
    ))
    return true
end

local function flush_packets()
    if SkeletonStream.spool == nil then
        return false
    end
    local ok, result = pcall(function()
        return SkeletonStream.spool:flush()
    end)
    return ok and result ~= nil
end

local function close_spool()
    if SkeletonStream.spool ~= nil then
        pcall(function()
            SkeletonStream.spool:flush()
            SkeletonStream.spool:close()
        end)
        SkeletonStream.spool = nil
    end
end

local function mark_rotation_if_needed()
    if is_pipe_transport() then
        SkeletonStream.rotation_pending = false
        return
    end
    local limit = tonumber(Config.skeleton_spool_max_bytes or 0) or 0
    if limit <= 0 or SkeletonStream.spool == nil then
        SkeletonStream.rotation_pending = false
        return
    end
    SkeletonStream.rotation_pending = SkeletonStream.spool_bytes_written >= limit
end

local function rotate_pending_spool()
    if (tonumber(Config.skeleton_spool_max_bytes or 0) or 0) <= 0 then
        SkeletonStream.rotation_pending = false
        return true
    end
    if not SkeletonStream.rotation_pending then
        return true
    end
    SkeletonStream.rotation_pending = false
    close_spool()
    local opened, spool_error = open_spool(true)
    if not opened then
        Log.warn("skeleton spool rotation failed; retrying automatically: " .. tostring(spool_error))
        SkeletonStream.samples_until_spool_retry = 0
    end
    return opened
end

local function next_frame(participant_count, sample)
    SkeletonStream.frame_sequence = SkeletonStream.frame_sequence + 1
    local frame = {
        sequence = SkeletonStream.frame_sequence,
        sample_unix_ms = os.time() * 1000,
        participant_count = participant_count,
        nominal_interval_us = math.max(1, math.floor(Config.skeleton_sample_interval_ms * 1000)),
    }
    if sample_clock_ok and type(SampleClock.capture) == "function" then
        frame.capture_us, frame.capture_clock_kind = SampleClock.capture(sample)
    end
    return frame
end

local function frame_end_json(frame, state, reason)
    local encoded = string.format(
        '{"type":"skeleton_frame_end","sessionId":"%s","frameSequence":%d,"timestampMs":%d,"sampleUnixMs":%d,"clockKind":"wall_seconds","participantCount":%d,"state":"%s","reason":"%s","edition":"%s","runtimeVariant":"%s","exporterVersion":"%s"%s}',
        json_escape(SkeletonStream.session_id), frame.sequence,
        frame.timestamp_ms or frame.sample_unix_ms, frame.sample_unix_ms,
        frame.participant_count, state, json_escape(reason), json_escape(Config.game_edition),
        json_escape(Config.runtime_variant), json_escape(exporter_version), timing_json(frame)
    )
    if Config.all_contact_sampling_enabled == true then
        encoded = string.sub(encoded,1,-2) .. ',"contactSelection":"all"}'
    end
    return encoded
end

local function write_empty_frame(state, reason)
    if not is_pipe_transport() then
        local idle_limit = tonumber(Config.skeleton_spool_idle_rotate_bytes or 0) or 0
        if state == "inactive" and idle_limit > 0 and SkeletonStream.spool_bytes_written >= idle_limit then
            SkeletonStream.rotation_pending = true
            rotate_pending_spool()
        end
    end
    local frame = next_frame(0)
    if not write_packet(frame_end_json(frame, state, reason)) or not flush_packets() then
        Log.warn("skeleton frame state write failed; reopening automatically")
        close_spool()
        SkeletonStream.samples_until_spool_retry = 0
    else
        mark_rotation_if_needed()
    end
end

local function stop_internal(reason, preserve_detector_cache)
    if not SkeletonStream.running then
        return
    end
    SkeletonStream.running = false
    _G.FD_TCODE_STREAM_TICK_HANDLER = nil
    SkeletonStream.loop_handle = nil
    if reason ~= "superseded-by-hot-reload" and SkeletonStream.spool ~= nil then
        write_empty_frame("stopped", reason)
    end
    close_spool()
    GenericHAnimeProbe.clear_cache()
    SkeletonStream.active_hanime_id = nil
    if preserve_detector_cache ~= true then
        HAnimeDetector.clear_cache()
    end
    Log.info(string.format(
        "skeleton sampling stopped reason=%s samples=%d packets=%d",
        tostring(reason or "manual"),
        SkeletonStream.sample_count,
        SkeletonStream.sequence
    ))
end

local function reset_action_cache_if_changed(identity)
    local next_hanime_id = tostring((identity or {}).hanime_id or "")
    if next_hanime_id == "" then
        return
    end
    local previous_hanime_id = SkeletonStream.active_hanime_id
    if previous_hanime_id ~= nil and previous_hanime_id ~= next_hanime_id then
        -- A direct wheel switch can keep the same live participant Actors. Drop
        -- only action-scoped rules and diagnostic signatures; the verified
        -- component registry remains intact, so this never triggers another
        -- object discovery pass or refreshes clothing/physics.
        GenericHAnimeProbe.clear_cache()
        Log.info(string.format(
            "HAnime action cache reset previous=%s next=%s",
            tostring(previous_hanime_id),
            tostring(next_hanime_id)
        ))
    end
    SkeletonStream.active_hanime_id = next_hanime_id
end

local function sample_once()
    if tonumber(_G.FD_TCODE_STREAM_GENERATION or 0) ~= SkeletonStream.generation then
        stop_internal("superseded-by-hot-reload")
        return
    end
    if not SkeletonStream.running then
        return
    end
    SkeletonStream.attempt_count = SkeletonStream.attempt_count + 1
    if SkeletonStream.spool == nil then
        if SkeletonStream.samples_until_spool_retry > 0 then
            SkeletonStream.samples_until_spool_retry = SkeletonStream.samples_until_spool_retry - 1
            return
        end
        local opened, spool_error = open_spool()
        if not opened then
            SkeletonStream.spool_retry_count = SkeletonStream.spool_retry_count + 1
            SkeletonStream.samples_until_spool_retry = math.max(
                1,
                math.floor(1000 / Config.skeleton_sample_interval_ms)
            )
            if SkeletonStream.spool_retry_count == 1 then
                Log.info("waiting for MotionBridge transport (" .. active_output_path() .. "): " .. tostring(spool_error))
            end
        end
        return
    end
    if not rotate_pending_spool() then
        return
    end
    SkeletonStream.samples_until_hanime_poll = SkeletonStream.samples_until_hanime_poll - 1
    if SkeletonStream.cached_hanime == nil or SkeletonStream.samples_until_hanime_poll <= 0 then
        SkeletonStream.cached_hanime = HAnimeDetector.sample()
        local poll_ms = (SkeletonStream.cached_hanime and SkeletonStream.cached_hanime.active == true)
            and 2000 or Config.hanime_poll_interval_ms
        SkeletonStream.samples_until_hanime_poll = math.max(
            1,
            math.floor(poll_ms / Config.skeleton_sample_interval_ms)
        )
    end
    local hanime = SkeletonStream.cached_hanime
    local identity = hanime.identity or {}
    local scene_state = hanime.scene_state or {}
    local state_key = table.concat({
        tostring(hanime.state),
        tostring(identity.hanime_id or "<none>"),
        tostring(hanime.reason or "<none>"),
        tostring(hanime.montage_count or 0),
        tostring(hanime.matched_montage_count or 0),
        tostring(hanime.unknown_montage_count or 0),
        tostring(hanime.hanime_anim_blueprint_count or 0),
        tostring(hanime.visible_anim_blueprint_count or 0),
        table.concat(hanime.visible_anim_blueprint_labels or {}, ","),
        table.concat(hanime.unknown_assets or {}, ","),
        tostring(scene_state.anim_id or "<none>"),
        tostring(scene_state.current_state or "<none>"),
    }, "|")
    if state_key ~= SkeletonStream.last_hanime_state_key then
        SkeletonStream.last_hanime_state_key = state_key
        Log.info(string.format(
            "HAnime gate state=%s active=%s id=%s hAnimId=%s hState=%s matchedMontages=%d unknownMontages=%d hAnimBlueprints=%d visibleAnimBlueprints=%d visibleClasses=%s unknownAssets=%s reason=%s",
            tostring(hanime.state),
            tostring(hanime.active),
            tostring(identity.hanime_id or "<none>"),
            tostring(scene_state.anim_id or "<none>"),
            tostring(scene_state.current_state or "<none>"),
            tonumber(hanime.matched_montage_count or 0),
            tonumber(hanime.unknown_montage_count or 0),
            tonumber(hanime.hanime_anim_blueprint_count or 0),
            tonumber(hanime.visible_anim_blueprint_count or 0),
            table.concat(hanime.visible_anim_blueprint_labels or {}, ","),
            table.concat(hanime.unknown_assets or {}, ","),
            tostring(hanime.reason or "<none>")
        ))
    end
    if not hanime.active then
        if SkeletonStream.was_hanime_active then
            GenericHAnimeProbe.clear_cache()
        end
        SkeletonStream.was_hanime_active = false
        SkeletonStream.active_hanime_id = nil
        if SkeletonStream.stop_when_inactive then
            write_empty_frame(hanime.state == "waiting" and "waiting" or "inactive", hanime.reason)
            stop_internal("hanime-inactive", true)
        else
            write_empty_frame(hanime.state == "waiting" and "waiting" or "inactive", hanime.reason)
        end
        return
    end
    SkeletonStream.was_hanime_active = true
    reset_action_cache_if_changed(identity)

    local sample, sample_error = GenericHAnimeProbe.sample(hanime)
    if sample == nil then
        if Config.all_contact_sampling_enabled == true then SkeletonStream.samples_until_hanime_poll = 0 end
        local warning_interval = math.max(1, math.floor(2000 / Config.skeleton_sample_interval_ms))
        if SkeletonStream.attempt_count == 1 or SkeletonStream.attempt_count % warning_interval == 0 then
            Log.warn("skeleton sample waiting: " .. tostring(sample_error))
        end
        write_empty_frame("waiting", sample_error)
        return
    end

    SkeletonStream.sample_count = SkeletonStream.sample_count + 1
    local timestamp_ms = SkeletonStream.timestamp_base_ms
        + (SkeletonStream.sample_count - 1) * Config.skeleton_sample_interval_ms
    local frame = next_frame(#sample.participants, sample)
    frame.timestamp_ms = timestamp_ms
    for frame_index, participant in ipairs(sample.participants) do
        local entries = {}
        for _, bone_name in ipairs(participant.bone_names) do
            table.insert(entries, bone_json(bone_name, participant.bones[bone_name]))
        end
        if not write_packet(packet_json(participant, timestamp_ms, entries, sample, frame, frame_index - 1)) then
            Log.warn("skeleton spool write failed; reopening automatically")
            close_spool()
            SkeletonStream.samples_until_spool_retry = 0
            return
        end
        SkeletonStream.sequence = SkeletonStream.sequence + 1
    end
    if not write_packet(frame_end_json(frame, frame.participant_count > 0 and "active" or "waiting",
            frame.participant_count > 0 and "" or "sample has no participants")) then
        Log.warn("skeleton frame end write failed; reopening automatically")
        close_spool()
        SkeletonStream.samples_until_spool_retry = 0
        return
    end
    SkeletonStream.samples_since_flush = SkeletonStream.samples_since_flush + 1
    local flush_interval = math.max(
        1,
        tonumber(Config.skeleton_spool_flush_interval_frames or 2)
    )
    if SkeletonStream.samples_since_flush >= flush_interval then
        if not flush_packets() then
            Log.warn("skeleton spool flush failed; reopening automatically")
            close_spool()
            SkeletonStream.samples_until_spool_retry = 0
            return
        end
        SkeletonStream.samples_since_flush = 0
        mark_rotation_if_needed()
    end

    local log_interval = math.max(1, tonumber(Config.skeleton_log_interval_frames or 500))
    if SkeletonStream.sample_count == 1 or SkeletonStream.sample_count % log_interval == 0 then
        Log.info(string.format(
            "skeleton sample=%d mode=generic-hanime id=%s binding=%d participants=%d packets=%d",
            SkeletonStream.sample_count,
            tostring(identity.hanime_id),
            tonumber(sample.binding_generation or 0),
            #sample.participants,
            SkeletonStream.sequence
        ))
    end

    if Config.skeleton_sample_limit > 0 and SkeletonStream.sample_count >= Config.skeleton_sample_limit then
        stop_internal("sample-limit")
    end
end

function SkeletonStream.start(options)
    if SkeletonStream.running then
        return
    end
    options = type(options) == "table" and options or {}
    if type(LoopInGameThreadWithDelay) ~= "function" then
        Log.error("LoopInGameThreadWithDelay is unavailable in this UE4SS build")
        return
    end
    _G.FD_TCODE_STREAM_GENERATION = tonumber(_G.FD_TCODE_STREAM_GENERATION or 0) + 1
    SkeletonStream.generation = _G.FD_TCODE_STREAM_GENERATION
    SkeletonStream.running = true
    SkeletonStream.sequence = 0
    SkeletonStream.rotation_pending = false
    SkeletonStream.sample_count = 0
    SkeletonStream.attempt_count = 0
    SkeletonStream.timestamp_base_ms = os.time() * 1000
    SkeletonStream.last_hanime_state_key = nil
    SkeletonStream.was_hanime_active = false
    SkeletonStream.active_hanime_id = nil
    SkeletonStream.cached_hanime = options.initial_hanime
    SkeletonStream.samples_until_hanime_poll = options.initial_hanime ~= nil
        and math.max(1, math.floor(Config.hanime_poll_interval_ms / Config.skeleton_sample_interval_ms))
        or 0
    SkeletonStream.samples_until_spool_retry = 0
    SkeletonStream.spool_retry_count = 0
    SkeletonStream.samples_since_flush = 0
    SkeletonStream.stop_when_inactive = options.stop_when_inactive == true
    GenericHAnimeProbe.clear_cache()
    if options.preserve_detector_cache ~= true then
        HAnimeDetector.clear_cache()
    end
    local opened, spool_error = open_spool()
    if not opened then
        Log.warn("skeleton spool unavailable at startup; retrying automatically: " .. tostring(spool_error))
        SkeletonStream.spool_retry_count = 1
        SkeletonStream.samples_until_spool_retry = math.max(
            1,
            math.floor(1000 / Config.skeleton_sample_interval_ms)
        )
    end
    local interval_ms = Config.skeleton_sample_interval_ms
    _G.FD_TCODE_STREAM_TICK_HANDLER = sample_once
    if _G.FD_TCODE_STREAM_LOOP_ACTIVE ~= true or _G.FD_TCODE_STREAM_LOOP_INTERVAL ~= interval_ms then
        _G.FD_TCODE_STREAM_LOOP_GENERATION = tonumber(_G.FD_TCODE_STREAM_LOOP_GENERATION or 0) + 1
        local loop_generation = _G.FD_TCODE_STREAM_LOOP_GENERATION
        _G.FD_TCODE_STREAM_LOOP_INTERVAL = interval_ms
        _G.FD_TCODE_STREAM_LOOP_ACTIVE = true
        SkeletonStream.loop_handle = LoopInGameThreadWithDelay(interval_ms, function()
            if tonumber(_G.FD_TCODE_STREAM_LOOP_GENERATION or 0) ~= loop_generation then
                return true
            end
            local handler = _G.FD_TCODE_STREAM_TICK_HANDLER
            if type(handler) == "function" then
                handler()
            end
            return false
        end)
    end
    -- The loop already executes on the game thread. Do not enqueue a second
    -- immediate action from an object/event callback; overlapping delayed
    -- actions are a known UE4SS crash path and the component may still be
    -- inside construction at this point.
end

function SkeletonStream.stop(options)
    options = type(options) == "table" and options or {}
    stop_internal(options.reason or "manual", options.preserve_detector_cache == true)
end

function SkeletonStream.toggle()
    if SkeletonStream.running then
        SkeletonStream.stop()
    else
        SkeletonStream.start()
    end
end

function SkeletonStream.notify_hanime_event()
    -- Event hooks run on the game thread and only request an immediate
    -- identity sample. UObject reads remain centralized in sample_once.
    SkeletonStream.samples_until_hanime_poll = 0
end

function SkeletonStream.set_detector(detector)
    if type(detector) == "table" and type(detector.sample) == "function" then
        HAnimeDetector = detector
        SkeletonStream.cached_hanime = nil
        SkeletonStream.samples_until_hanime_poll = 0
        return true
    end
    return false
end

function SkeletonStream.is_running()
    return SkeletonStream.running == true
end

return SkeletonStream
