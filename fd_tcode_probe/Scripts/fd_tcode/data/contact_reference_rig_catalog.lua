-- Edition-scoped rig/appendage declarations. Maintain this file directly.
-- Migrated from the previously declared reference chains; this is not new
-- runtime calibration evidence. No action IDs, categories, phases, targets or
-- world-space contact coordinates are stored or consulted here.
-- Bone positions/rotations are sampled live. Sylph's fixed fallback length
-- describes its drill geometry and is transformed by its current bone pose.
-- Body planes and primary-component/AnimBP binding gates remain separate.
return {
    edition = "demo-ue4.25",
    evidenceStatus = "declared_chains_pending_runtime_calibration",
    catalogEntries = {
        {["id"] = "nonhuman-demo-ue4.25-byakhee", ["participantTags"] = {"Byakhee"}, ["monsterDirectory"] = "Byakhee", ["roleKey"] = "nonhuman_byakhee", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Byakhee"}},
        {["id"] = "nonhuman-demo-ue4.25-deepone", ["participantTags"] = {"DeepOne"}, ["monsterDirectory"] = "DeepOne", ["roleKey"] = "nonhuman_deepone", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_DeepOne"}},
        {["id"] = "nonhuman-demo-ue4.25-elderthingsupplemental", ["participantTags"] = {"ElderThingSupplemental"}, ["monsterDirectory"] = "ElderThingSupplemental", ["roleKey"] = "nonhuman_elderthingsupplemental", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_ElderThing"}},
        {["id"] = "nonhuman-demo-ue4.25-ghast", ["participantTags"] = {"Ghast"}, ["monsterDirectory"] = "Ghast", ["roleKey"] = "nonhuman_ghast", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Ghast"}},
        {["id"] = "nonhuman-demo-ue4.25-hound", ["participantTags"] = {"Hound", "HoundOfTindalos", "1_Hound", "2_Hound", "3_Hound", "4_Hound", "HoundOfTindalos_01"}, ["monsterDirectory"] = "Hound", ["roleKey"] = "nonhuman_hound", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Hound"}},
        {["id"] = "nonhuman-demo-ue4.25-lloigor", ["participantTags"] = {"lloigor", "Lloigor", "1_Lloigor", "Lloigor_01"}, ["monsterDirectory"] = "Lloigor", ["roleKey"] = "nonhuman_lloigor", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Lloigor"}},
        {["id"] = "nonhuman-demo-ue4.25-shaggaisupplemental", ["participantTags"] = {"ShaggaiSupplemental"}, ["monsterDirectory"] = "ShaggaiSupplemental", ["roleKey"] = "nonhuman_shaggaisupplemental", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Shaggai"}},
        {["id"] = "nonhuman-demo-ue4.25-skorpiossupplemental", ["participantTags"] = {"SkorpiosSupplemental"}, ["monsterDirectory"] = "SkorpiosSupplemental", ["roleKey"] = "nonhuman_skorpiossupplemental", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Skorpios_Crawler"}},
        {["id"] = "nonhuman-demo-ue4.25-sylph", ["participantTags"] = {"Montage", "Montage_MAX", "Montage_MIN"}, ["monsterDirectory"] = "Sylph", ["roleKey"] = "nonhuman_sylph", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Sylph"}},
        {["id"] = "nonhuman-demo-ue4.25-tentacle", ["participantTags"] = {"Tentacle"}, ["monsterDirectory"] = "Tentacle", ["roleKey"] = "nonhuman_tentacle", ["edition"] = "demo-ue4.25", ["assetNames"] = {"Mesh_Tentacle"}},
    },
    references = {
        ["nonhuman-demo-ue4.25-byakhee"] = {
            {["originBone"] = "jj1_M", ["directionBone"] = "jj_joint02", ["tipBone"] = "jj_joint07", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-deepone"] = {
            {["originBone"] = "JJ02_joint1", ["directionBone"] = "JJ02_joint2", ["tipBone"] = "JJ02_joint15", ["supportBone"] = "M_Hips", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-elderthingsupplemental"] = {
            {["originBone"] = "Antennae_joint1", ["directionBone"] = "Antennae_joint2", ["tipBone"] = "Antennae_joint41", ["supportBone"] = "Head_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-ghast"] = {
            {["originBone"] = "Ghast_jj_joint1", ["directionBone"] = "Ghast_jj_joint2", ["tipBone"] = "Ghast_jj_joint16", ["supportBone"] = "M_Hips", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-hound"] = {
            -- Demo mesh hierarchy and live oral sampling identify this shaft.
            -- Use its whole axis; the short proximal helper bends separately.
            {["originBone"] = "KnotBnA", ["directionBone"] = "knotBn10", ["tipBone"] = "knotBn10", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "Tail0_M", ["directionBone"] = "Tail1_M", ["tipBone"] = "Tail8_M", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "Tongue1", ["directionBone"] = "Tongue2", ["tipBone"] = "Tongue71", ["supportBone"] = "RootPart1_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-lloigor"] = {
            {["originBone"] = "j01_joint1", ["directionBone"] = "j01_joint2", ["tipBone"] = "j01_joint21", ["supportBone"] = "Spine4_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "j02_joint1", ["directionBone"] = "j02_joint2", ["tipBone"] = "j02_joint21", ["supportBone"] = "Spine4_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-shaggaisupplemental"] = {
            {["originBone"] = "Tail1Part1_M", ["directionBone"] = "Tail1Part2_M", ["tipBone"] = "joint4", ["supportBone"] = "Tail1_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-skorpiossupplemental"] = {
            {["originBone"] = "Tail001_M", ["directionBone"] = "Tail002_M", ["tipBone"] = "tail14", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-demo-ue4.25-sylph"] = {
            {["originBone"] = "Drill3", ["directionBone"] = "Drill3_0", ["tipBone"] = "Drill3_0", ["supportBone"] = "mouth_M", ["outputAxes"] = {"L0"}, ["normalization"] = "activity_window", ["axisFallback"] = {["evidence"] = "REFSKELT Drill3->Drill3_0 is +local_x; PSA child transform is coincident", ["lengthCm"] = 8.005407333, ["mode"] = "origin_local_x_reference_length"}},
        },
        ["nonhuman-demo-ue4.25-tentacle"] = {
            -- Each native skin chain controls a separate appendage. These are
            -- Demo endpoints; Playtest uses different controls and bind poses.
            {["originBone"] = "a1Joint0splineIkBnA", ["directionBone"] = "a1Joint60Bn9", ["tipBone"] = "a1Joint60Bn9", ["supportBone"] = "body_joint", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "a2Joint0splineIkBnA", ["directionBone"] = "a2Joint60Bn9", ["tipBone"] = "a2Joint60Bn9", ["supportBone"] = "body_joint", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "aa3_1splineIkBnA", ["directionBone"] = "a3Joint59Bn9", ["tipBone"] = "a3Joint59Bn9", ["supportBone"] = "body_joint", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "bJoint0splineIkBnA", ["directionBone"] = "bJoint59Bn8", ["tipBone"] = "bJoint59Bn8", ["supportBone"] = "body_joint", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
    },
}
