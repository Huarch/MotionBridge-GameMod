-- Edition-scoped rig/appendage declarations. Maintain this file directly.
-- Migrated from the previously declared reference chains; this is not new
-- runtime calibration evidence. No action IDs, categories, phases, targets or
-- world-space contact coordinates are stored or consulted here.
-- Bone positions/rotations are sampled live. Sylph's fixed fallback length
-- describes its drill geometry and is transformed by its current bone pose.
-- Body planes and primary-component/AnimBP binding gates remain separate.
return {
    edition = "playtest-ue5",
    evidenceStatus = "declared_chains_pending_runtime_calibration",
    catalogEntries = {
        {["id"] = "nonhuman-playtest-ue5-deepone", ["participantTags"] = {"DeepOne", "DeepOne_01", "DeepOne_A_01", "DeepOne_B_01"}, ["monsterDirectory"] = "DeepOne", ["roleKey"] = "nonhuman_deepone", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_DeepOne"}},
        {["id"] = "nonhuman-playtest-ue5-elderthing", ["participantTags"] = {"ElderThing", "ElderThing_01"}, ["monsterDirectory"] = "ElderThing", ["roleKey"] = "nonhuman_elderthing", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_ElderThing"}},
        {["id"] = "nonhuman-playtest-ue5-flycreature", ["participantTags"] = {"Byakhee_01", "Byakhee"}, ["monsterDirectory"] = "FlyCreature", ["roleKey"] = "nonhuman_flycreature", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Byakhee"}},
        {["id"] = "nonhuman-playtest-ue5-ghast", ["participantTags"] = {"Ghast_01", "Ghast"}, ["monsterDirectory"] = "Ghast", ["roleKey"] = "nonhuman_ghast", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Ghast"}},
        {["id"] = "nonhuman-playtest-ue5-ghoul", ["participantTags"] = {"Ghoul_A_01", "Ghoul_B_01"}, ["monsterDirectory"] = "Ghoul", ["roleKey"] = "nonhuman_ghoul", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Ghoul"}},
        {["id"] = "nonhuman-playtest-ue5-greatraceofyith", ["participantTags"] = {"Tentacle", "Yith", "Yith_01"}, ["monsterDirectory"] = "GreatRaceofYith", ["roleKey"] = "nonhuman_greatraceofyith", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Tentacle"}},
        {["id"] = "nonhuman-playtest-ue5-guge", ["participantTags"] = {"Gug_01"}, ["monsterDirectory"] = "guge", ["roleKey"] = "nonhuman_guge", ["edition"] = "playtest-ue5", ["assetNames"] = {"SM_gug"}},
        {["id"] = "nonhuman-playtest-ue5-hippocamp_1", ["participantTags"] = {"Hippocamp_01"}, ["monsterDirectory"] = "Hippocamp_1", ["roleKey"] = "nonhuman_hippocamp_1", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Hippocamp"}},
        {["id"] = "nonhuman-playtest-ue5-hound", ["participantTags"] = {"Hound", "HoundOfTindalos_01", "HoundOfTindalos", "Hound_A_01", "Hound_01"}, ["monsterDirectory"] = "Hound", ["roleKey"] = "nonhuman_hound", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Hound", "Mesh_HoundRemake"}},
        {["id"] = "nonhuman-playtest-ue5-lloigor", ["participantTags"] = {"lloigor", "Lloigor", "Lloigor_01"}, ["monsterDirectory"] = "Lloigor", ["roleKey"] = "nonhuman_lloigor", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Lloigor"}},
        {["id"] = "nonhuman-playtest-ue5-migo_2", ["participantTags"] = {"MiGo_warrior_01", "MigoWarrior_01", "Migowarrior_01", "migo_warrior_01", "Shaggai_A_01"}, ["monsterDirectory"] = "Migo_2", ["roleKey"] = "nonhuman_migo_2", ["edition"] = "playtest-ue5", ["assetNames"] = {"migo_warrior"}},
        {["id"] = "nonhuman-playtest-ue5-revenantofsaaitii_1", ["participantTags"] = {"Saaitii_01"}, ["monsterDirectory"] = "RevenantOfSaaitii_1", ["roleKey"] = "nonhuman_revenantofsaaitii_1", ["edition"] = "playtest-ue5", ["assetNames"] = {"Saaitii"}},
        {["id"] = "nonhuman-playtest-ue5-shaggai", ["participantTags"] = {"Drone_A", "Drone_B", "DroneA", "DroneB", "Drone", "MiGoNymph_01", "MiGoNymph_A", "MiGoNymph_A_01", "MiGoNymph_B_01", "MiGoNymph_B", "Shaggai_A_01"}, ["monsterDirectory"] = "Shaggai", ["roleKey"] = "nonhuman_shaggai", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Shaggai"}},
        {["id"] = "nonhuman-playtest-ue5-shantak", ["participantTags"] = {"Shantak_01"}, ["monsterDirectory"] = "Shantak", ["roleKey"] = "nonhuman_shantak", ["edition"] = "playtest-ue5", ["assetNames"] = {"Shantak_New"}},
        {["id"] = "nonhuman-playtest-ue5-skorpios", ["participantTags"] = {"scorpion", "SpawnOfBasatan_01", "Scorpion", "SpawnOfBasatan", "Scorpio", "Scorpio_01", "Scorpio_A_01", "Scorpio_B_01"}, ["monsterDirectory"] = "Skorpios", ["roleKey"] = "nonhuman_skorpios", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Skorpios_Crawler"}},
        {["id"] = "nonhuman-playtest-ue5-sylph", ["participantTags"] = {"Montage", "Montage_MAX", "Montage_MIN", "Sylph_Rig_01"}, ["monsterDirectory"] = "Sylph", ["roleKey"] = "nonhuman_sylph", ["edition"] = "playtest-ue5", ["assetNames"] = {"Mesh_Sylph"}},
        {["id"] = "nonhuman-playtest-ue5-tchotcho", ["participantTags"] = {"TchoTcho_01", "tchotcho_01", "tchotchoA_01", "tchotchoB_01"}, ["monsterDirectory"] = "TchoTcho", ["roleKey"] = "nonhuman_tchotcho", ["edition"] = "playtest-ue5", ["assetNames"] = {"tchotcho"}},
        {["id"] = "nonhuman-playtest-ue5-yeyan", ["participantTags"] = {"Nightgaunt_01"}, ["monsterDirectory"] = "yeyan", ["roleKey"] = "nonhuman_yeyan", ["edition"] = "playtest-ue5", ["assetNames"] = {"nightgaunt"}},
    },
    references = {
        ["alet-humanoid"] = {
            {["supportBone"] = "M_Hips", ["tipBone"] = "M_Gen", ["directionBone"] = "M_Gen", ["originBone"] = "M_Hips", ["outputAxes"] = {"L0"}, ["normalization"] = "reference_length"},
        },
        ["anya-humanoid"] = {
            {["supportBone"] = "M_Hips", ["tipBone"] = "M_Gen", ["directionBone"] = "M_Gen", ["originBone"] = "M_Hips", ["outputAxes"] = {"L0"}, ["normalization"] = "reference_length"},
        },
        ["juzi-humanoid"] = {
            {["supportBone"] = "M_Hips", ["tipBone"] = "M_Gen", ["directionBone"] = "M_Gen", ["originBone"] = "M_Hips", ["outputAxes"] = {"L0"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-deepone"] = {
            {["referenceId"] = "deepone_main", ["originBone"] = "JJ02_joint1", ["directionBone"] = "JJ02_joint15", ["tipBone"] = "JJ02_joint15", ["supportBone"] = "M_Hips",
                ["chainBones"] = {"JJ02_joint1", "JJ02_joint4", "JJ02_joint8", "JJ02_joint12", "JJ02_joint15"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R1", "R2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-elderthing"] = {
            -- Native skin weights place this shaft above Head_M. Petals1
            -- belongs to the lower body and is not the contact appendage.
            {["referenceId"] = "elderthing_tentacle", ["originBone"] = "Tentacle1", ["directionBone"] = "TentacleB37", ["tipBone"] = "TentacleB37", ["supportBone"] = "Head_M",
                ["chainBones"] = {"Tentacle1", "TentacleB9", "TentacleB18", "TentacleB28", "TentacleB37"},
                ["radiusMeters"] = 0.06, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-flycreature"] = {
            {["originBone"] = "jj1_M", ["directionBone"] = "jj_joint07", ["tipBone"] = "jj_joint07", ["supportBone"] = "jj1_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-ghast"] = {
            {["referenceId"] = "ghast_main", ["originBone"] = "Ghast_jj_joint1", ["directionBone"] = "Ghast_jj_joint16", ["tipBone"] = "Ghast_jj_joint16", ["supportBone"] = "M_Hips",
                ["chainBones"] = {"Ghast_jj_joint1", "Ghast_jj_joint5", "Ghast_jj_joint9", "Ghast_jj_joint13", "Ghast_jj_joint16"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R1", "R2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-ghoul"] = {
            {["originBone"] = "JJ_joint", ["directionBone"] = "JJ_join_Skin14", ["tipBone"] = "JJ_join_Skin14", ["supportBone"] = "JJ_joint", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-greatraceofyith"] = {
            -- Four independently skinned appendages; the waist is body support.
            {["referenceId"] = "yith_cirrus_a", ["originBone"] = "A_cirrus1", ["directionBone"] = "A_cirrus68", ["tipBone"] = "A_cirrus68", ["supportBone"] = "body_joint",
                ["chainBones"] = {"A_cirrus1", "A_cirrus18", "A_cirrus35", "A_cirrus52", "A_cirrus68"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["referenceId"] = "yith_cirrus_b", ["originBone"] = "B_cirrus1", ["directionBone"] = "B_cirrus70", ["tipBone"] = "B_cirrus70", ["supportBone"] = "body_joint",
                ["chainBones"] = {"B_cirrus1", "B_cirrus18", "B_cirrus35", "B_cirrus53", "B_cirrus70"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["referenceId"] = "yith_cirrus_c", ["originBone"] = "C_cirrus1", ["directionBone"] = "C_cirrus70", ["tipBone"] = "C_cirrus70", ["supportBone"] = "body_joint",
                ["chainBones"] = {"C_cirrus1", "C_cirrus18", "C_cirrus35", "C_cirrus53", "C_cirrus70"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["referenceId"] = "yith_cirrus_d", ["originBone"] = "D_cirrus1", ["directionBone"] = "D_cirrus69", ["tipBone"] = "D_cirrus69", ["supportBone"] = "body_joint",
                ["chainBones"] = {"D_cirrus1", "D_cirrus18", "D_cirrus35", "D_cirrus52", "D_cirrus69"},
                ["radiusMeters"] = 0.055, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-guge"] = {
            {["originBone"] = "JJ_skin1", ["directionBone"] = "JJ_skin21", ["tipBone"] = "JJ_skin21", ["supportBone"] = "JJ_skin1", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-hippocamp_1"] = {
            {["originBone"] = "JJ_skin1", ["directionBone"] = "JJ_skin28", ["tipBone"] = "JJ_skin28", ["supportBone"] = "JJ_skin1", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-hound"] = {
            -- Both Playtest Hound meshes contain these physical endpoints.
            -- Read their live whole-shaft axis, independently of tail/tongue.
            {["originBone"] = "KnotBnA", ["directionBone"] = "knotBn10", ["tipBone"] = "knotBn10", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "Tail0_M", ["directionBone"] = "Tail8_M", ["tipBone"] = "Tail8_M", ["supportBone"] = "Root_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "Tongue1", ["directionBone"] = "Tongue71", ["tipBone"] = "Tongue71", ["supportBone"] = "RootPart1_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-lloigor"] = {
            {["originBone"] = "j01_joint1", ["directionBone"] = "j01_joint21", ["tipBone"] = "j01_joint21", ["supportBone"] = "j01_joint1", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
            {["originBone"] = "j02_joint1", ["directionBone"] = "j02_joint21", ["tipBone"] = "j02_joint21", ["supportBone"] = "j02_joint1", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-migo_2"] = {
            {["originBone"] = "tail_C0_0_jnt", ["directionBone"] = "tail_C0_44_jnt", ["tipBone"] = "tail_C0_44_jnt", ["supportBone"] = "spine_C0_4_jnt", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-revenantofsaaitii_1"] = {
            {["originBone"] = "penis_root", ["directionBone"] = "penis_joint36", ["tipBone"] = "penis_joint36", ["supportBone"] = "penis_root", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-shaggai"] = {
            {["originBone"] = "Tail1_M", ["directionBone"] = "joint4", ["tipBone"] = "joint4", ["supportBone"] = "Reoot_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-shantak"] = {
            {["originBone"] = "JJ2splineIkBnA", ["directionBone"] = "JJ2splineIkBn20", ["tipBone"] = "JJ2splineIkBn20", ["supportBone"] = "JJ2splineIkBnA", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-skorpios"] = {
            -- The tail bends: its first short joint points about 90 degrees
            -- away from the live base-to-tip chord in the recorded experiment.
            -- Use the sampled endpoint for both the direction and the span.
            {["originBone"] = "Tail001_M", ["directionBone"] = "tail14", ["tipBone"] = "tail14", ["supportBone"] = "Tail001_M", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-sylph"] = {
            -- Native Mesh_Sylph LOD0: the distal drill vertex is rigidly
            -- weighted to Drill3_0, 18.558635 cm beyond that joint. The old
            -- 8.005407 cm REFSKELT segment ends at the joint, not the mesh tip.
            {referenceId="sylph_drill", originBone="Drill3", directionBone="Drill3_0", tipBone="Drill3_0", supportBone="Drill3",
                radiusMeters=0.05, lateralSpanMeters=0.10,
                outputAxes={"L0"}, normalization="activity_window",
                tipOffsetMeters={0.185586348, 0.000253948, 0.000000276}},
        },
        ["nonhuman-playtest-ue5-tchotcho"] = {
            {["originBone"] = "JJ_skin1splineIkBnA", ["directionBone"] = "JJ_skin1splineIkBn20", ["tipBone"] = "JJ_skin1splineIkBn20", ["supportBone"] = "JJ_skin1splineIkBnA", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
        ["nonhuman-playtest-ue5-yeyan"] = {
            -- The genital cap is skinned to tail_C0_0..5; the primary mesh
            -- skins its terminal shaft to JJ_size1..6. Wing motion is not
            -- this appendage. Use matching whole-axis direction and span.
            {["originBone"] = "tail_C0_0_Jnt", ["directionBone"] = "JJ_size6", ["tipBone"] = "JJ_size6", ["supportBone"] = "spine_C0_pelvis_Jnt", ["outputAxes"] = {"L0", "L1", "L2"}, ["normalization"] = "activity_window"},
        },
    },
}
