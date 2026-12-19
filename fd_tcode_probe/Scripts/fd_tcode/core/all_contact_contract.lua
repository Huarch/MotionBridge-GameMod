-- Edition-scoped rig facts, independent of action ID, category and phase.
local Config = require("fd_tcode.config")
local function optional(name)
    local ok, value = pcall(require, "fd_tcode.data." .. name)
    return ok and type(value) == "table" and value or {}
end
local Surfaces = optional("target_frame_catalog")
local Rigs = require("fd_tcode.data.contact_reference_rig_catalog")
local Planes = optional("body_plane_catalog")
local DrivenPoses = optional("driven_pose_catalog")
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
                "orientationOriginBone", "orientationBone", "secondaryOriginBone", "orientationLeftBone", "orientationRightBone", "contactInteriorBone"}) do
                bone(frame[field])
            end
            for _, segment in ipairs(frame.contactSegments or {}) do
                bone(segment[1])
                bone(segment[2])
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
            referenceTipOffsetMeters = candidate.tipOffsetMeters,
            referenceChainBones = candidate.chainBones,
            referenceId = candidate.referenceId,
            referenceRadiusMeters = candidate.radiusMeters,
            referenceAxialSpanMeters = candidate.axialSpanMeters,
            referenceLateralSpanMeters = candidate.lateralSpanMeters,
        }
        references[#references + 1] = frame
        for _, field in ipairs({"referenceOriginBone", "referenceDirectionBone", "referenceTipBone", "referenceSupportBone"}) do bone(frame[field]) end
        for _, chain_bone in ipairs(candidate.chainBones or {}) do bone(chain_bone) end
        if plane then
            for _, field in ipairs({"centerBone", "forwardBone", "leftBone", "rightBone"}) do bone(plane[field]) end
        end
    end
    -- A rig declares all of its reference appendages once. The current action,
    -- category and phase never select a bone chain or a contact coordinate.
    if Rigs.edition == edition then
        for _, candidate in ipairs((Rigs.references or {})[entry.id] or {}) do
            reference(candidate, candidate.outputAxes, candidate.normalization)
        end
    end
    if entry.nonhuman_direct ~= true and entry.motion_role == "male" then
        local f = entry.functional or {}
        -- Verified against unpacked Playtest MeshMaleB_Skeleton.uasset:
        -- Penis01..Penis09 form a 9-joint chain. Sample 5 ordered nodes so
        -- MotionBridge tracks curved shaft arc length and RMF local orientation
        -- while keeping Penis01 -> Penis09 as the 2-point fallback.
        local male_chain = nil
        if f.primary_origin == "Penis01" and f.extended_tip == "Penis09" then
            male_chain = {"Penis01", "Penis03", "Penis05", "Penis07", "Penis09"}
        end
        reference({referenceId="humanoid_male_main", originBone=f.primary_origin, directionBone=f.extended_tip,
            tipBone=f.extended_tip, supportBone=f.support, chainBones=male_chain},
            {"L0","L1","L2","R0","R1","R2"})
        local frame = references[1]
        if frame then
            frame.referencePlane = {mode="humanoid_pelvis",centerBone="M_Hips",forwardBone="M_Spine1",leftBone="L_Thigh",rightBone="R_Thigh"}
            for _, name in ipairs({"M_Hips","M_Spine1","L_Thigh","R_Thigh"}) do bone(name) end
        end
    end
    table.sort(references, function(a,b)
        return (a.referenceOriginBone .. "|" .. a.referenceTipBone) < (b.referenceOriginBone .. "|" .. b.referenceTipBone)
    end)
    if #targets == 0 and #references == 0 then return nil, "rig has no declared contact geometry" end
    local driven_pose = DrivenPoses.edition == edition and (DrivenPoses.poses or {})[entry.id] or nil
    if driven_pose then
        bone(driven_pose.rootBone)
        bone(driven_pose.targetBone)
    end
    local contacts = {}
    for _, frame in ipairs(targets) do contacts[#contacts + 1] = frame.sourceBone end
    local result = {kind="all_contacts", source="rig-all-contacts-v1", role=entry.motion_role or entry.role,
        bone_names=names, preferred_bone_names=contacts, target_frames=targets,
        reference_frames=references, driven_pose=driven_pose, source_bones={}, all_contacts=true}
    cache[key] = result
    return result
end
return Contract
