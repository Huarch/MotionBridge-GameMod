-- Edition-scoped rig facts, independent of action ID, category and phase.
local Config = require("fd_tcode.config")
local function optional(name)
    local ok, value = pcall(require, "fd_tcode.data." .. name)
    return ok and type(value) == "table" and value or {}
end
local Surfaces = optional("target_frame_catalog")
local Profiles = optional("nonhuman_direct_output_profile_data")
local Planes = optional("body_plane_catalog")
local Sylph = optional("sylph_direct_l0_profile_data")
local FF = optional("female_female_direct_l0_profile_data")
local Contract = {}
local cache = {}

function Contract.resolve(entry)
    local edition = tostring(Config.game_edition or "")
    local key = edition .. ":" .. tostring(entry.id or "")
    if cache[key] then return cache[key] end
    local names, seen, targets, references, reference_seen = {}, {}, {}, {}, {}
    local function bone(name)
        if type(name) == "string" and name ~= "" and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    if Surfaces.edition == edition then
        for _, frame in ipairs((Surfaces.catalogs or {})[entry.id] or {}) do
            targets[#targets + 1] = frame
            for _, field in ipairs({"sourceBone", "originBone", "forwardBone", "leftBone", "rightBone",
                "orientationOriginBone", "orientationBone", "secondaryOriginBone", "orientationLeftBone", "orientationRightBone"}) do
                bone(frame[field])
            end
        end
    end
    if #targets == 0 then
        -- Position-only rig facts remain useful without borrowing another
        -- character's contact plane or fabricating rotational landmarks.
        for _, semantic in ipairs({"vaginal_origin","anal_origin","mouth_origin","right_hand","left_hand",
            "right_foot","left_foot","right_breast_contact","left_breast_contact"}) do
            local name = (entry.functional or {})[semantic]
            if type(name) == "string" and name ~= "" then
                targets[#targets + 1] = {mode="point",sourceBone=name,originBone=name,contactSemantic=semantic}
                bone(name)
            end
        end
    end
    local function reference(candidate, axes, normalization)
        local signature = table.concat({candidate.originBone or "", candidate.directionBone or "",
            candidate.tipBone or "", candidate.supportBone or ""}, "|")
        if signature == "|||" or reference_seen[signature] then return end
        reference_seen[signature] = true
        local plane = ((Planes[edition] or {})[entry.monster_directory or ""])
        local frame = {
            source = "rig-contact-reference-v1", deviceOutput = "enabled",
            referenceOriginBone = candidate.originBone, referenceDirectionBone = candidate.directionBone,
            referenceTipBone = candidate.tipBone, referenceSupportBone = plane and plane.centerBone or candidate.supportBone,
            referencePlane = plane, l0Normalization = normalization or "reference_length",
            outputAxes = axes or {"L0", "L1", "L2"}, axisFallback = candidate.axisFallback,
        }
        references[#references + 1] = frame
        for _, field in ipairs({"referenceOriginBone", "referenceDirectionBone", "referenceTipBone", "referenceSupportBone"}) do bone(frame[field]) end
        if plane then
            for _, field in ipairs({"centerBone", "forwardBone", "leftBone", "rightBone"}) do bone(plane[field]) end
        end
    end
    if entry.nonhuman_direct == true then
        -- Collect distinct appendages, e.g. Hound tail/tongue and both Lloigor
        -- chains. Sorting profile IDs makes output independent of Lua hash order.
        local profiles, ids = (Profiles.profiles or {})[edition] or {}, {}
        for id in pairs(profiles) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local profile = profiles[id]
            if profile.deviceOutput == "enabled" or profile.deviceOutput == "l0_only" then
                for _, candidate in ipairs(profile.referenceCandidates or {}) do
                    if candidate.monsterDirectory == entry.monster_directory then
                        reference(candidate, {"L0", "L1", "L2"}, "activity_window")
                    end
                end
            end
        end
        -- A same-bone Sylph tip needs its rig-calibrated length, never a zero
        -- length axis or a guessed game-wide size.
        local sylph_profiles = edition == "demo-ue4.25" and Sylph.demo_profiles or Sylph.profiles
        for _, profile in pairs(sylph_profiles or {}) do
            for _, candidate in ipairs(profile.referenceCandidates or {}) do
                if candidate.monsterDirectory == entry.monster_directory and candidate.axisFallback then
                    for _, frame in ipairs(references) do
                        if frame.referenceOriginBone == candidate.originBone then
                            frame.axisFallback = candidate.axisFallback
                            frame.outputAxes = {"L0"}
                        end
                    end
                end
            end
        end
    elseif entry.motion_role == "male" then
        local f = entry.functional or {}
        -- The short proximal segment bends independently during setup/main
        -- transitions. The measured reference spans the whole declared shaft;
        -- its direction and length must describe the same finite segment.
        reference({originBone=f.primary_origin, directionBone=f.extended_tip,
            tipBone=f.extended_tip, supportBone=f.support}, {"L0","L1","L2","R0","R1","R2"})
        local frame = references[1]
        if frame then
            frame.referencePlane = {mode="humanoid_pelvis",centerBone="M_Hips",forwardBone="M_Spine1",leftBone="L_Thigh",rightBone="R_Thigh"}
            for _, name in ipairs({"M_Hips","M_Spine1","L_Thigh","R_Thigh"}) do bone(name) end
        end
    end
    -- Preserve source-backed female reference chains as well as their target
    -- surfaces. A phase may change which participant supplies the reference.
    if FF.edition == edition then
        for _, profile in pairs(FF.profiles or {}) do
            if profile.referenceCatalog == entry.id and type(profile.referenceBones) == "table" then
                reference(profile.referenceBones, {"L0"})
            end
        end
    end
    table.sort(references, function(a,b)
        return (a.referenceOriginBone .. "|" .. a.referenceTipBone) < (b.referenceOriginBone .. "|" .. b.referenceTipBone)
    end)
    if #targets == 0 and #references == 0 then return nil, "rig has no declared contact geometry" end
    local contacts = {}
    for _, frame in ipairs(targets) do contacts[#contacts + 1] = frame.sourceBone end
    local result = {kind="all_contacts", source="rig-all-contacts-v1", role=entry.motion_role or entry.role,
        bone_names=names, preferred_bone_names=contacts, target_frames=targets,
        reference_frames=references, source_bones={}, all_contacts=true}
    cache[key] = result
    return result
end
return Contract
