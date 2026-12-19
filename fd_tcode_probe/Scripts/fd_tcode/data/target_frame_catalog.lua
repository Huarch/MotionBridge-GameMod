-- Demo UE4.25 target contact surfaces verified from exported REFSKELT data.
-- Vaginal direction uses the rigid M_Gen axes verified from both Demo rigs;
-- a torso/thigh plane describes the torso, not the entrance direction.
-- Other uncalibrated planes retain their landmark estimates.
-- Desktop and VR native rigs both place the distal palm at finger F02,
-- not the F01 pivots near the wrist. Actual finite finger chains supplement
-- the palm triangle; mouth contact occupies an explicit inner channel.

local function plane(source, origin, forward, left, right, translation_mode)
    return {
        mode = "plane_normal",
        translationMode = translation_mode or "",
        sourceBone = source,
        originBone = origin,
        forwardBone = forward,
        leftBone = left,
        rightBone = right,
    }
end

local function entrance(source, origin)
    local frame = plane(source, origin, "M_Spine1", "L_Thigh", "R_Thigh", "plane_intersection")
    -- `mode` remains self-describing for a running serializer that predates
    -- translationMode during an F10 hot reload.
    frame.mode = "plane_intersection"
    return frame
end

local function axis(source, origin, base, tangent_from, tangent_to)
    return {
        mode = "axis_tangent",
        sourceBone = source,
        originBone = origin,
        forwardBone = base,
        leftBone = tangent_from,
        rightBone = tangent_to,
    }
end

local function vaginal_entrance()
    local frame = entrance("M_Gen", "M_Gen")
    frame.contactSemantic = "vaginal_origin"
    -- Contact occupies the finite opening-to-inner-pivot channel. A rotating
    -- entrance can move off the shaft while the inner landmark remains in
    -- contact; this does not move the signal's physical entrance anchor.
    frame.contactInteriorBone = "M_Gen"
    -- M_Gen is the internal rigid pivot. Measure the entrance at the centre
    -- of its paired middle labial landmarks, using live positions rather
    -- than a fixed rest-pose offset or the internal pivot's depth.
    frame.originMode = "lateral_midpoint"
    frame.leftBone = "L_Labia_Minora3"
    frame.rightBone = "R_Labia_Minora3"
    -- Native UE transforms place the rim mainly along M_Gen +Y, and
    -- left-to-right along -X. ActorX exports mirror Y; native axes are used.
    frame.orientationBone = "M_Gen"
    frame.orientationUpAxis = "+local_y"
    frame.orientationRightAxis = "-local_x"
    return frame
end

local function declared(frame, semantic)
    frame.contactSemantic = semantic
    if semantic == "right_foot" or semantic == "left_foot" then frame.mode = "foot_surface" end
    return frame
end

local function hand_frame(side)
    -- Verified independently against all three Demo Desktop and VR bodies.
    -- These are rig facts, never an animation-dependent offset or name guess.
    local source = side .. "_Hand"
    local function joint(finger, index)
        return side .. "_" .. finger .. "_F0" .. index
    end
    local right = side == "R"
    local frame = declared(plane(source, source, joint("Middle", 2),
        joint(right and "Pinky" or "Index", 2), joint(right and "Index" or "Pinky", 2)),
        right and "right_hand" or "left_hand")
    frame.mode = "hand_surface"
    frame.contactSegments = {}
    for _, finger in ipairs({"Thumb", "Index", "Middle", "Ring", "Pinky"}) do
        local count = finger == "Thumb" and 3 or 4
        for index = 1, count - 1 do
            frame.contactSegments[#frame.contactSegments + 1] = {joint(finger, index), joint(finger, index + 1)}
        end
    end
    return frame
end

local function mouth_frame()
    local frame = declared(entrance("M_Jaw", "M_Jaw"), "mouth_origin")
    frame.originMode = "lateral_midpoint"
    frame.contactInteriorBone = "M_TongueRoot"
    frame.forwardBone = "M_LowerLip_Base"
    frame.leftBone = "L_LipCorner"
    frame.rightBone = "R_LipCorner"
    frame.orientationOriginBone = "M_Head"
    frame.orientationLeftBone = "L_Eye1"
    frame.orientationRightBone = "R_Eye1"
    return frame
end

local function legacy_woman_frames()
    return {
        vaginal_entrance(),
        declared(entrance("M_AnusInside", "M_AnusInside"), "anal_origin"),
        hand_frame("R"),
        hand_frame("L"),
        declared(plane("R_Foot", "R_Foot", "R_Toe", "R_ToeE_01", "R_ToeA_01"), "right_foot"),
        declared(plane("L_Foot", "L_Foot", "L_Toe", "L_ToeA_01", "L_ToeE_01"), "left_foot"),
        declared(axis("R_Breast_Nipple", "R_Breast_Nipple", "R_Breast", "L_Breast", "R_Breast"), "right_breast_contact"),
        declared(axis("L_Breast_Nipple", "L_Breast_Nipple", "L_Breast", "L_Breast", "R_Breast"), "left_breast_contact"),
        mouth_frame(),
    }
end

return {
    schema_version = 2,
    edition = "demo-ue4.25",
    evidence = "Demo Mesh_Alet, Mesh_Erika and MeshAnya REFSKELT; native-axis convention checked against live Alet",
    catalogs = {
        ["alet-humanoid"] = legacy_woman_frames(),
        ["erika-humanoid"] = legacy_woman_frames(),
        ["anya-humanoid"] = legacy_woman_frames(),
    },
}
