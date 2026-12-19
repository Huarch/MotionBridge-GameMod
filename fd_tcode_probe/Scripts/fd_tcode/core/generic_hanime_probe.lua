local Log = require("fd_tcode.core.log")
local MotionContract = require("fd_tcode.core.hanime_motion_contract")
local Config = require("fd_tcode.config")
local Safe = require("fd_tcode.core.safe")
local SkeletonCatalog = require("fd_tcode.core.skeleton_catalog")

local GenericHAnimeProbe = {}

local binding_generation = 0
local binding_signature = nil
local bone_fnames = {}
local last_validated_identity = nil
local last_validated_revision = nil
local frames_since_scene_validate = 0
local SCENE_VALIDATE_STRIDE_FRAMES = 12

local get_bone_index, does_socket_exist
local bone_presence = {}

local function optional_function(path)
    local ok, fn = pcall(StaticFindObject, path)
    if ok and (type(fn) == "function" or Safe.is_object(fn)) then return fn end
    return false
end

local function get_address(object)
    return object:GetAddress()
end

local function object_key(object)
    local ok, address = pcall(get_address, object)
    if ok and type(address) == "number" and address > 0 then return address end
    return object
end

local function read_property(component, property)
    return component[property]
end

local function mesh_key(component, property)
    local ok, mesh = pcall(read_property, component, property)
    if not ok then return nil end
    if type(mesh) == "string" then return mesh end
    if Safe.is_object(mesh) then return object_key(mesh) end
end

-- Read the active asset once per participant, not once per landmark. The same
-- component can be reused with a different mesh without a binding change.
local function presence_cache(component, binding_key)
    if get_bone_index == nil then
        get_bone_index = optional_function("/Script/Engine.SkinnedMeshComponent:GetBoneIndex")
        does_socket_exist = optional_function("/Script/Engine.SceneComponent:DoesSocketExist")
    end
    if not get_bone_index and not does_socket_exist then return nil end
    local key = object_key(component)
    local mesh = mesh_key(component, "SkeletalMesh")
        or mesh_key(component, "SkinnedAsset") or binding_key
    local cached = bone_presence[key]
    if not cached or cached.mesh ~= mesh then
        cached = { mesh = mesh, names = {} }
        bone_presence[key] = cached
    end
    return cached.names
end

-- GetSocketTransform can return a valid component transform for a missing
-- bone. Only trust typed answers; unavailable APIs retain the legacy path.
local function bone_exists(component, name, fname, cache)
    if not cache then return true end
    if cache[name] ~= nil then return cache[name] end
    local known = true
    if get_bone_index then
        local ok, index = pcall(get_bone_index, component, fname)
        known = ok and type(index) == "number"
        if known and index < 0 then
            cache[name] = false
            return false
        end
    end
    if does_socket_exist then
        local ok, exists = pcall(does_socket_exist, component, fname)
        if ok and exists == false then
            cache[name] = false
            return false
        end
        known = known and ok and exists == true
    end
    if known then cache[name] = true end
    return true
end

local function component_is_live(component)
    if not Safe.is_object(component) then
        return false
    end
    local registered_ok, registered = pcall(function()
        return component:IsRegistered()
    end)
    return not registered_ok or registered ~= false
end

local function read_bone(component, bone_name, presence)
    local socket_name = bone_fnames[bone_name]
    if socket_name == nil then
        local fname_ok, value = pcall(FName, bone_name)
        if not fname_ok then
            return nil, "FName failed: " .. tostring(value)
        end
        socket_name = value
        bone_fnames[bone_name] = socket_name
    end
    if not bone_exists(component, bone_name, socket_name, presence) then
        return nil, "bone/socket not found"
    end
    local call_ok, transform = pcall(function()
        return component:GetSocketTransform(socket_name, 0)
    end)
    if not call_ok then
        return nil, tostring(transform)
    end
    local values = Safe.transform_values(transform)
    if values == nil then
        return nil, "transform fields unreadable"
    end
    local valid, reason = Safe.is_valid_transform(values)
    if not valid then
        return nil, reason
    end
    return values, nil
end

local function read_component(binding, identity)
    local component = binding.component
    local entry = binding.catalog_entry
    if entry == nil then
        local _, matched_entry = SkeletonCatalog.match_component(component)
        entry = matched_entry
    end
    if entry == nil then
        return nil, "component is not in the unpacked skeleton catalog"
    end

    local contract, contract_error = MotionContract.resolve(entry, identity)
    if contract == nil then
        return nil, contract_error or "HAnime motion contract unavailable"
    end
    local requested_bone_names = contract.bone_names or {}
    if #requested_bone_names == 0 then
        return nil, string.format(
            "catalog %s has no minimal motion bone for category %s",
            tostring(entry.id),
            tostring(identity.category or "other")
        )
    end
    local bone_names, bones = {}, {}
    -- A target's direction landmarks and alternative contacts may be absent
    -- while its primary position remains fresh. References and old contracts
    -- without declared contact frames retain their complete-read requirement.
    local partial_contact = contract.all_contacts == true
        or (contract.kind == "target" and #(contract.target_frames or {}) > 0)
    local first_read_error = nil
    local source_bones = contract.source_bones or {}
    local presence = presence_cache(component, binding.instance_key or entry.id)
    for _, bone_name in ipairs(requested_bone_names) do
        local source_bone_name = source_bones[bone_name] or bone_name
        local bone, read_error = read_bone(component, source_bone_name, presence)
        if bone == nil then
            local detail = source_bone_name .. "=" .. tostring(read_error)
            if not partial_contact then return nil, detail end
            first_read_error = first_read_error or detail
        else
            bones[bone_name] = bone
            table.insert(bone_names, bone_name)
        end
    end
    if partial_contact then
        local has_contact_position = false
        for _, frame in ipairs(contract.target_frames or {}) do
            local center_available = frame.originMode ~= "lateral_midpoint"
                or (bones[frame.leftBone] ~= nil and bones[frame.rightBone] ~= nil)
            if center_available and bones[frame.sourceBone] ~= nil and bones[frame.originBone] ~= nil then
                has_contact_position = true
                break
            end
        end
        for _, frame in ipairs(contract.reference_frames or {}) do
            if bones[frame.referenceOriginBone] and bones[frame.referenceSupportBone]
                and (frame.axisFallback or (bones[frame.referenceDirectionBone] and bones[frame.referenceTipBone])) then
                has_contact_position = true
            end
        end
        if not has_contact_position then
            return nil, "contact position unavailable: " .. tostring(first_read_error)
        end
    end
    if Config.motion_debug_enabled == true then
        local emitted = {}
        for _, bone_name in ipairs(bone_names) do
            emitted[bone_name] = true
        end
        for _, debug_bone_name in ipairs(contract.debug_bone_names or {}) do
            if not emitted[debug_bone_name] then
                local debug_bone = read_bone(component, debug_bone_name, presence)
                if debug_bone ~= nil then
                    emitted[debug_bone_name] = true
                    bones[debug_bone_name] = debug_bone
                    table.insert(bone_names, debug_bone_name)
                end
            end
        end
    end
    if next(bones) == nil then
        return nil, "catalog has no stream bones"
    end
    return {
        component = component,
        component_name = binding.component_name or Safe.object_name(component) or "<unknown>",
        component_match_method = (binding.component_evidence or {}).method,
        instance_key = binding.instance_key,
        catalog = entry.id,
        catalog_role = entry.role,
        role = contract.role,
        bone_names = bone_names,
        preferred_bone_names = contract.preferred_bone_names or {},
        -- The target contract is built from the edition-specific unpacked
        -- skeleton catalog.  Export it explicitly so the bridge never has to
        -- infer a genital/anal/mouth socket from a generic bone-name list.
        contact_bone_names = (contract.kind == "target" or contract.all_contacts) and (contract.preferred_bone_names or {}) or {},
        target_frames = contract.target_frames or {},
        reference_frames = contract.reference_frames or {},
        driven_pose = contract.driven_pose,
        all_contacts = contract.all_contacts == true,
        participant_tag = binding.participant_tag,
        participant_slot = binding.participant_slot,
        participant_priority = binding.participant_priority or 0,
        bones = bones,
        motion_contract_kind = contract.kind,
        motion_contract_source = contract.source,
        direct_geometry = contract.direct_geometry,
    }, nil
end

local function unique_live_bindings(identity)
    local result = {}
    local seen = {}
    local source = identity and identity.participant_bindings or {}
    if #source == 0 and identity ~= nil then
        for _, component in ipairs(identity.matched_components or {}) do
            table.insert(source, {
                component = component,
                component_name = Safe.object_name(component),
                participant_tag = "runtime_fallback",
                participant_slot = "generic",
                participant_priority = 0,
            })
        end
    end
    for _, binding in ipairs(source) do
        local component = binding.component
        if component_is_live(component) then
            local name = Safe.object_name(component)
            if name ~= nil and not seen[name] then
                seen[name] = true
                table.insert(result, binding)
            end
        end
    end
    return result
end

local function assign_stable_indices(participants)
    table.sort(participants, function(a, b)
        if a.role == b.role then
            if a.participant_priority ~= b.participant_priority then
                return a.participant_priority < b.participant_priority
            end
            if a.catalog == b.catalog then
                return a.component_name < b.component_name
            end
            return a.catalog < b.catalog
        end
        return a.role < b.role
    end)
    local counts = {}
    for _, participant in ipairs(participants) do
        local index = counts[participant.role] or 0
        counts[participant.role] = index + 1
        participant.role_index = index
        participant.model_name = string.format("fd:%s:%d", participant.catalog, index)
        participant.stable_key = string.format("fallen-doll:%s:%d", participant.role, index)
        if participant.all_contacts then
            participant.stable_key = "fallen-doll:" .. participant.catalog .. ":" .. participant.component_name
            if participant.instance_key then participant.stable_key = participant.stable_key .. ":" .. participant.instance_key end
        end
    end
end

local function update_binding(participants, hanime_id)
    local parts = { tostring(hanime_id or "<none>") }
    for _, participant in ipairs(participants) do
        table.insert(parts, participant.stable_key .. "=" .. participant.component_name)
    end
    local signature = table.concat(parts, "|")
    if signature ~= binding_signature then
        binding_signature = signature
        binding_generation = binding_generation + 1
        local labels = {}
        for _, participant in ipairs(participants) do
            table.insert(labels, string.format(
                "%s[%d bones,%s,%s]",
                participant.stable_key,
                #participant.bone_names,
                tostring(participant.motion_contract_source or "unknown"),
                tostring(participant.component_match_method or "unknown-match")
            ))
        end
        Log.info(string.format(
            "generic HAnime binding generation=%d id=%s participants=%d %s",
            binding_generation,
            tostring(hanime_id or "<none>"),
            #participants,
            table.concat(labels, ",")
        ))
    end
end

function GenericHAnimeProbe.sample(hanime)
    if hanime == nil or hanime.active ~= true then
        return nil, "HAnime gate is not active"
    end
    local identity = hanime.identity or {}
    local scene_binding = identity.binding_source == "demo_local_experiment_instances"
        and require("fd_tcode.core.experiment_binding") or nil
    if scene_binding ~= nil then
        local identity_changed = (identity ~= last_validated_identity)
            or (identity.binding_revision ~= last_validated_revision)
        frames_since_scene_validate = frames_since_scene_validate + 1
        if identity_changed or frames_since_scene_validate >= SCENE_VALIDATE_STRIDE_FRAMES then
            local valid, reason = scene_binding.validate(identity)
            if not valid then
                last_validated_identity = nil
                last_validated_revision = nil
                frames_since_scene_validate = 0
                return nil, reason
            end
            last_validated_identity = identity
            last_validated_revision = identity.binding_revision
            frames_since_scene_validate = 0
        end
    end
    if type(identity.motion_reference_missing) == "table" and #identity.motion_reference_missing > 0 then
        return nil, "motion contract reference missing after restricted rescan: "
            .. table.concat(identity.motion_reference_missing, ",")
    end
    local bindings = unique_live_bindings(identity)
    if Config.all_contact_sampling_enabled == true and #bindings ~= #(identity.participant_bindings or {}) then
        return nil, "all-contact participant binding incomplete"
    end
    if #bindings == 0 then
        return nil, "exact HAnime has no live registered participant components"
    end

    local participants = {}
    local errors = {}
    for _, binding in ipairs(bindings) do
        local participant, read_error = read_component(binding, identity)
        if participant ~= nil then
            table.insert(participants, participant)
        elseif #errors < 4 then
            table.insert(errors, tostring(read_error))
        end
    end
    if #errors > 0 then
        -- Never emit a reference-only or target-only frame. F8Studio retains
        -- the last value for a missing model, so a partial frame could combine
        -- fresh data with a stale contact point and create false motion.
        return nil, "participant mapping incomplete: " .. table.concat(errors, "; ")
    end
    if #participants == 0 then
        return nil, "registered participant bone reads failed: " .. table.concat(errors, "; ")
    end

    assign_stable_indices(participants)
    update_binding(participants, identity.hanime_id)
    return {
        participants = participants,
        binding_generation = binding_generation,
        hanime_identity = identity,
        hanime_state = hanime.state,
        matched_pose = identity.hanime_id,
        matched_pose_status = "exact_hanime_active",
    }, nil
end

function GenericHAnimeProbe.clear_cache()
    bone_presence = {}
    get_bone_index, does_socket_exist = nil, nil
    binding_signature = nil
    last_validated_identity = nil
    last_validated_revision = nil
    frames_since_scene_validate = 0
end

return GenericHAnimeProbe
