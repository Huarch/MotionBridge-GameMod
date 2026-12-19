-- Playtest target contact surfaces, version-isolated from Demo.
-- Legacy women use their static M_* rigs. ADA alone uses her UE5.7 generated
-- pelvis/gen/rectum and lowercase limb hierarchy. Penetration entrances opt
-- into plane_intersection. Vaginal positions use the paired external rim;
-- their normals use the rig's rigid native gen axes, not deforming rim bones.
-- Hands declare a wrist/knuckle palm plus actual finite finger chains. F01 on
-- M_* rigs lies near the wrist; F02 is the palm's distal landmark. ADA uses
-- its own first phalanges. Mouths declare an entrance-to-tongue-root channel.

local function plane(source, origin, forward, left, right, translation_mode)
    return { mode = "plane_normal", sourceBone = source, originBone = origin,
        forwardBone = forward, leftBone = left, rightBone = right,
        translationMode = translation_mode or "" }
end

local function entrance(source, origin, forward, left, right)
    local frame = plane(source, origin, forward, left, right, "plane_intersection")
    -- Keep the mode itself self-describing as well. During F10 the existing
    -- skeleton_stream serializer cannot replace its local JSON closure, but it
    -- already forwards `mode`; a normal restart additionally emits the newer
    -- translationMode field.
    frame.mode = "plane_intersection"
    return frame
end

local function axis(source, origin, base, tangent_from, tangent_to)
    return { mode = "axis_tangent", sourceBone = source, originBone = origin,
        forwardBone = base, leftBone = tangent_from, rightBone = tangent_to }
end

local function vaginal_entrance(source, origin, forward, left, right)
    local frame = entrance(source, origin, forward, left, right)
    frame.contactSemantic = "vaginal_origin"
    return frame
end

local function declared(frame, semantic)
    frame.contactSemantic = semantic
    if semantic == "right_foot" or semantic == "left_foot" then frame.mode = "foot_surface" end
    return frame
end

local function hand_frame(side, ada)
    -- These names are native rig facts, verified for all ten Playtest bodies.
    -- They never depend on an animation, camera, world offset or nearest actor.
    local source = ada and ("hand_" .. side) or (side .. "_Hand")
    local function joint(finger, index)
        if ada then return string.lower(finger) .. "_0" .. index .. "_" .. side end
        return side .. "_" .. finger .. "_F0" .. index
    end
    local right = side == "R" or side == "r"
    local level = ada and 1 or 2
    local frame = declared(plane(source, source, joint("Middle", level),
        joint(right and "Pinky" or "Index", level), joint(right and "Index" or "Pinky", level)),
        right and "right_hand" or "left_hand")
    frame.mode = "hand_surface"
    frame.contactSegments = {}
    for _, finger in ipairs({"Thumb", "Index", "Middle", "Ring", "Pinky"}) do
        local count = (ada or finger == "Thumb") and 3 or 4
        for index = 1, count - 1 do
            frame.contactSegments[#frame.contactSegments + 1] = {joint(finger, index), joint(finger, index + 1)}
        end
    end
    return frame
end

local function mouth_frame(frame, head, left_eye, right_eye, interior)
    frame.contactSemantic = "mouth_origin"
    frame.originMode = "lateral_midpoint"
    frame.contactInteriorBone = interior or "M_TongueRoot"
    if head ~= nil then
        frame.orientationOriginBone = head
        frame.orientationLeftBone = left_eye
        frame.orientationRightBone = right_eye
    end
    return frame
end

local function old_static_frames()
    return {
        vaginal_entrance("M_Gen", "M_Gen", "M_Spine1", "L_Thigh", "R_Thigh"),
        declared(entrance("M_AnusInside", "M_AnusInside", "M_Spine1", "L_Thigh", "R_Thigh"), "anal_origin"),
        hand_frame("R"),
        hand_frame("L"),
        declared(plane("R_Foot", "R_Foot", "R_Toe", "R_ToeE_01", "R_ToeA_01"), "right_foot"),
        declared(plane("L_Foot", "L_Foot", "L_Toe", "L_ToeA_01", "L_ToeE_01"), "left_foot"),
        declared(axis("R_Breast_Nipple", "R_Breast_Nipple", "R_Breast", "L_Breast", "R_Breast"), "right_breast_contact"),
        declared(axis("L_Breast_Nipple", "L_Breast_Nipple", "L_Breast", "L_Breast", "R_Breast"), "left_breast_contact"),
        mouth_frame(entrance("M_Jaw", "M_Jaw", "M_LowerLip_Base", "L_LipCorner", "R_LipCorner"), "M_Head", "L_Eye1", "R_Eye1"),
    }
end

local function new_static_frames(options)
    local anal_origin = options.analOrigin
    return {
        vaginal_entrance("M_Gen", "M_Gen", "M_Spine1", "L_Thigh", "R_Thigh"),
        declared(entrance(anal_origin, anal_origin, options.analForward or "M_Spine1", "L_Thigh", "R_Thigh"), "anal_origin"),
        hand_frame("R"),
        hand_frame("L"),
        declared(plane("R_Foot", "R_Foot", "R_Toe", "R_ToeE_01", "R_ToeA_01"), "right_foot"),
        declared(plane("L_Foot", "L_Foot", "L_Toe", "L_ToeA_01", "L_ToeE_01"), "left_foot"),
        declared(axis(options.rightNipple, options.rightNipple, "R_Breast_pvt_start", "L_Breast_pvt_start", "R_Breast_pvt_start"), "right_breast_contact"),
        declared(axis(options.leftNipple, options.leftNipple, "L_Breast_pvt_start", "L_Breast_pvt_start", "R_Breast_pvt_start"), "left_breast_contact"),
        mouth_frame(entrance(options.mouth, options.mouth, "Lower_lip", "L_lip_corner", "R_lip_corner"), options.head, "L_eye_ball", "R_eye_ball"),
    }
end

local ada_frames = {
    vaginal_entrance("gen", "gen", "spine_01", "thigh_l", "thigh_r"),
    declared(entrance("rectum", "rectum", "spine_01", "thigh_l", "thigh_r"), "anal_origin"),
    hand_frame("r", true),
    hand_frame("l", true),
    declared(plane("foot_r", "foot_r", "ball_r", "littletoe_01_r", "bigtoe_01_r"), "right_foot"),
    declared(plane("foot_l", "foot_l", "ball_l", "bigtoe_01_l", "littletoe_01_l"), "left_foot"),
    declared(axis("nipple_r", "nipple_r", "breast_root_r", "breast_root_l", "breast_root_r"), "right_breast_contact"),
    declared(axis("nipple_l", "nipple_l", "breast_root_l", "breast_root_l", "breast_root_r"), "left_breast_contact"),
    mouth_frame(entrance("FACIAL_C_Jaw", "FACIAL_C_Jaw", "FACIAL_C_LipLower", "FACIAL_L_LipCorner", "FACIAL_R_LipCorner"),
        nil, nil, nil, "FACIAL_C_Tongue1"),
}

local function rim_frames(frames, gen, left, right, right_axis)
    -- Per-rig reference-pose facts, never an action/phase or world offset.
    -- Native gen +Y points toward the external rim. ADA's lateral axis is
    -- opposite to the M_Gen rigs; Talon's right-side numbering is reversed.
    local frame = frames[1]
    frame.contactInteriorBone = gen
    frame.originMode = "lateral_midpoint"
    frame.leftBone, frame.rightBone = left, right
    frame.orientationBone = gen
    frame.orientationUpAxis = "+local_y"
    frame.orientationRightAxis = right_axis or "-local_x"
    return frames
end

local function old_rim_frames()
    return rim_frames(old_static_frames(), "M_Gen", "L_Labia_Minora3", "R_Labia_Minora3")
end

local function new_rim_frames(options)
    return rim_frames(new_static_frames(options), "M_Gen", options.rimLeft, options.rimRight)
end

return {
    schema_version = 2,
    edition = "playtest-ue5",
    evidence = "current UE5.7 native main-body reference skeletons: rim positions and gen-local axes; ADA uses its own generated rig",
    catalogs = {
        ["alet-humanoid"] = old_rim_frames(),
        ["anya-humanoid"] = old_rim_frames(),
        ["erika-humanoid"] = old_rim_frames(),
        ["ada-humanoid"] = rim_frames(ada_frames, "gen", "L_LabiaMinora_8", "R_LabiaMinora_8", "+local_x"),
        ["galatea-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_5_SRT", rimRight = "R_LabiaMinora_5_SRT", head = "Head_master", analOrigin = "M_Anus_Inside1", mouth = "M_Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
        ["talon-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_4_SRT", rimRight = "R_LabiaMinora_5_SRT", analOrigin = "M_Anus_1_SRT", analForward = "M_Anus_2_SRT", mouth = "Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
        ["celia-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_4_SRT", rimRight = "R_LabiaMinora_4_SRT", analOrigin = "M_Anus_Inside", mouth = "Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
        ["elizabeth-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_4_SRT", rimRight = "R_LabiaMinora_4_SRT", analOrigin = "M_Anus_Inside", mouth = "Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
        ["juzi-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_4_SRT", rimRight = "R_LabiaMinora_4_SRT", head = "M_Head", analOrigin = "M_Anus_Inside", mouth = "Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
        ["yanshi-humanoid"] = new_rim_frames({ rimLeft = "L_LabiaMinora_5_SRT", rimRight = "R_LabiaMinora_5_SRT", head = "Head_master", analOrigin = "M_Anus_Inside1", mouth = "M_Jaw_master", rightNipple = "R_Breast_nipple", leftNipple = "L_Breast_nipple" }),
    },
}
