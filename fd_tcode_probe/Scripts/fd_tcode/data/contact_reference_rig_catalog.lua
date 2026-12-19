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
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-elderthing"] = {
            -- Native Mesh_ElderThing ref skeleton: Tentacle1..Tentacle40 form
            -- the 225 cm main shaft (144..369 cm) terminating at TentacleB37
            -- (374.4 cm). TentacleB1..B36 are four 9-joint radial crown petals
            -- around the tip and must not be used as shaft centerline nodes.
            {["referenceId"] = "elderthing_tentacle", ["originBone"] = "Tentacle1", ["directionBone"] = "TentacleB37", ["tipBone"] = "TentacleB37", ["supportBone"] = "Head_M",
                ["chainBones"] = {"Tentacle1", "Tentacle10", "Tentacle20", "Tentacle30", "Tentacle35", "Tentacle40", "TentacleB37"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-flycreature"] = {
            {["referenceId"] = "byakhee_main", ["originBone"] = "jj1_M", ["directionBone"] = "jj_joint07", ["tipBone"] = "jj_joint07", ["supportBone"] = "jj1_M",
                ["chainBones"] = {"jj1_M", "jj_joint03", "jj_joint05", "jj_joint07"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-ghast"] = {
            {["referenceId"] = "ghast_main", ["originBone"] = "Ghast_jj_joint1", ["directionBone"] = "Ghast_jj_joint16", ["tipBone"] = "Ghast_jj_joint16", ["supportBone"] = "M_Hips",
                ["chainBones"] = {"Ghast_jj_joint1", "Ghast_jj_joint5", "Ghast_jj_joint9", "Ghast_jj_joint13", "Ghast_jj_joint16"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-ghoul"] = {
            {["referenceId"] = "ghoul_main", ["originBone"] = "JJ_joint", ["directionBone"] = "JJ_join_Skin14", ["tipBone"] = "JJ_join_Skin14", ["supportBone"] = "JJ_joint",
                ["chainBones"] = {"JJ_joint", "JJ_join_Skin3", "JJ_join_Skin7", "JJ_join_Skin11", "JJ_join_Skin14"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-greatraceofyith"] = {
            -- Four independently skinned appendages; the waist is body support.
            {["referenceId"] = "yith_cirrus_a", ["originBone"] = "A_cirrus1", ["directionBone"] = "A_cirrus68", ["tipBone"] = "A_cirrus68", ["supportBone"] = "body_joint",
                ["chainBones"] = {"A_cirrus1", "A_cirrus18", "A_cirrus35", "A_cirrus52", "A_cirrus68"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "yith_cirrus_b", ["originBone"] = "B_cirrus1", ["directionBone"] = "B_cirrus70", ["tipBone"] = "B_cirrus70", ["supportBone"] = "body_joint",
                ["chainBones"] = {"B_cirrus1", "B_cirrus18", "B_cirrus35", "B_cirrus53", "B_cirrus70"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "yith_cirrus_c", ["originBone"] = "C_cirrus1", ["directionBone"] = "C_cirrus70", ["tipBone"] = "C_cirrus70", ["supportBone"] = "body_joint",
                ["chainBones"] = {"C_cirrus1", "C_cirrus18", "C_cirrus35", "C_cirrus53", "C_cirrus70"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "yith_cirrus_d", ["originBone"] = "D_cirrus1", ["directionBone"] = "D_cirrus69", ["tipBone"] = "D_cirrus69", ["supportBone"] = "body_joint",
                ["chainBones"] = {"D_cirrus1", "D_cirrus18", "D_cirrus35", "D_cirrus52", "D_cirrus69"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-guge"] = {
            {["referenceId"] = "gug_main", ["originBone"] = "JJ_skin1", ["directionBone"] = "JJ_skin21", ["tipBone"] = "JJ_skin21", ["supportBone"] = "JJ_skin1",
                ["chainBones"] = {"JJ_skin1", "JJ_skin6", "JJ_skin11", "JJ_skin16", "JJ_skin21"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-hippocamp_1"] = {
            {["referenceId"] = "hippocamp_main", ["originBone"] = "JJ_skin1", ["directionBone"] = "JJ_skin28", ["tipBone"] = "JJ_skin28", ["supportBone"] = "JJ_skin1",
                ["chainBones"] = {"JJ_skin1", "JJ_skin8", "JJ_skin15", "JJ_skin22", "JJ_skin28"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-hound"] = {
            -- Both Playtest Hound meshes contain these physical endpoints.
            -- Read their live whole-shaft axis, independently of tail/tongue.
            {["referenceId"] = "hound_main", ["originBone"] = "KnotBnA", ["directionBone"] = "knotBn10", ["tipBone"] = "knotBn10", ["supportBone"] = "Root_M",
                ["chainBones"] = {"KnotBnA", "KnotBn3", "knotBn5", "knotBn8", "knotBn10"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "hound_tail", ["originBone"] = "Tail0_M", ["directionBone"] = "Tail8_M", ["tipBone"] = "Tail8_M", ["supportBone"] = "Root_M",
                ["chainBones"] = {"Tail0_M", "Tail2_M", "Tail4_M", "Tail6_M", "Tail8_M"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "hound_tongue", ["originBone"] = "Tongue1", ["directionBone"] = "Tongue71", ["tipBone"] = "Tongue71", ["supportBone"] = "RootPart1_M",
                ["chainBones"] = {"Tongue1", "Tongue18", "Tongue36", "Tongue54", "Tongue71"},
                ["radiusMeters"] = 0.05, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-lloigor"] = {
            {["referenceId"] = "lloigor_1", ["originBone"] = "j01_joint1", ["directionBone"] = "j01_joint21", ["tipBone"] = "j01_joint21", ["supportBone"] = "j01_joint1",
                ["chainBones"] = {"j01_joint1", "j01_joint6", "j01_joint11", "j01_joint16", "j01_joint21"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
            {["referenceId"] = "lloigor_2", ["originBone"] = "j02_joint1", ["directionBone"] = "j02_joint21", ["tipBone"] = "j02_joint21", ["supportBone"] = "j02_joint1",
                ["chainBones"] = {"j02_joint1", "j02_joint6", "j02_joint11", "j02_joint16", "j02_joint21"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-migo_2"] = {
            {["referenceId"] = "migo_tail", ["originBone"] = "tail_C0_0_jnt", ["directionBone"] = "tail_C0_44_jnt", ["tipBone"] = "tail_C0_44_jnt", ["supportBone"] = "spine_C0_4_jnt",
                ["chainBones"] = {"tail_C0_0_jnt", "tail_C0_11_jnt", "tail_C0_22_jnt", "tail_C0_33_jnt", "tail_C0_44_jnt"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-revenantofsaaitii_1"] = {
            {["referenceId"] = "saaitii_main", ["originBone"] = "penis_root", ["directionBone"] = "penis_joint36", ["tipBone"] = "penis_joint36", ["supportBone"] = "penis_root",
                ["chainBones"] = {"penis_root", "penis_joint9", "penis_joint18", "penis_joint27", "penis_joint36"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-shaggai"] = {
            {["referenceId"] = "shaggai_tail", ["originBone"] = "Tail1_M", ["directionBone"] = "joint4", ["tipBone"] = "joint4", ["supportBone"] = "Reoot_M",
                ["chainBones"] = {"Tail1_M", "Tail3_M", "Tail0Part2_M", "Tail21_M", "Tail41Part2_M", "Tail61_M", "joint4"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-shantak"] = {
            {["referenceId"] = "shantak_main", ["originBone"] = "JJ2splineIkBnA", ["directionBone"] = "JJ2splineIkBn20", ["tipBone"] = "JJ2splineIkBn20", ["supportBone"] = "JJ2splineIkBnA",
                ["chainBones"] = {"JJ2splineIkBnA", "JJ2splineIkBn5", "JJ2splineIkBn10", "JJ2splineIkBn15", "JJ2splineIkBn20"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-skorpios"] = {
            -- The tail bends: its first short joint points about 90 degrees
            -- away from the live base-to-tip chord in the recorded experiment.
            -- Sample 5 verified centerline nodes along the full curved tail.
            {["referenceId"] = "skorpios_tail", ["originBone"] = "Tail001_M", ["directionBone"] = "tail14", ["tipBone"] = "tail14", ["supportBone"] = "Tail001_M",
                ["chainBones"] = {"Tail001_M", "Tail003_M", "Tail004splineIkBnABn5", "tail10", "tail14"},
                ["radiusMeters"] = 0.06, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.14,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-sylph"] = {
            -- Native Mesh_Sylph LOD0: the distal drill vertex is rigidly
            -- weighted to Drill3_0, 18.558635 cm beyond that joint. The old
            -- 8.005407 cm REFSKELT segment ends at the joint, not the mesh tip.
            {referenceId="sylph_drill", originBone="Drill3", directionBone="Drill3_0", tipBone="Drill3_0", supportBone="Drill3",
                radiusMeters=0.05, axialSpanMeters=0.18, lateralSpanMeters=0.10,
                outputAxes={"L0", "L1", "L2", "R0", "R1", "R2"}, normalization="reference_length",
                tipOffsetMeters={0.185586348, 0.000253948, 0.000000276}},
            -- Native Mesh_Sylph LOD0: massage scenes scale Drill3 to 0 and
            -- drive Vibrator2 -> Vibrator2_0 instead. The distal vibrator
            -- vertex is rigidly weighted to Vibrator2_0, 15.894327 cm beyond
            -- that joint.
            {referenceId="sylph_vibrator", originBone="Vibrator2", directionBone="Vibrator2_0", tipBone="Vibrator2_0", supportBone="Vibrator2",
                radiusMeters=0.05, axialSpanMeters=0.18, lateralSpanMeters=0.10,
                outputAxes={"L0", "L1", "L2", "R0", "R1", "R2"}, normalization="reference_length",
                tipOffsetMeters={0.158943270, -0.000328970, -0.000035990}},
        },
        ["nonhuman-playtest-ue5-tchotcho"] = {
            {["referenceId"] = "tchotcho_main", ["originBone"] = "JJ_skin1splineIkBnA", ["directionBone"] = "JJ_skin1splineIkBn20", ["tipBone"] = "JJ_skin1splineIkBn20", ["supportBone"] = "JJ_skin1splineIkBnA",
                ["chainBones"] = {"JJ_skin1splineIkBnA", "JJ_skin1splineIkBn5", "JJ_skin1splineIkBn10", "JJ_skin1splineIkBn15", "JJ_skin1splineIkBn20"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
        ["nonhuman-playtest-ue5-yeyan"] = {
            -- The tail runs tail_C0_0_Jnt..tail_C0_37_Jnt (0..145 cm) and the
            -- terminal shaft continues through JJ_size1..6 (149..168 cm). Wing
            -- motion is not this appendage. Sample 8 ordered nodes along the
            -- full tail-to-tip centerline with finer spacing near the tip.
            {["referenceId"] = "nightgaunt_main", ["originBone"] = "tail_C0_0_Jnt", ["directionBone"] = "JJ_size6", ["tipBone"] = "JJ_size6", ["supportBone"] = "spine_C0_pelvis_Jnt",
                ["chainBones"] = {"tail_C0_0_Jnt", "tail_C0_10_Jnt", "tail_C0_20_Jnt", "tail_C0_30_Jnt", "tail_C0_35_Jnt", "JJ_size1", "JJ_size3", "JJ_size6"},
                ["radiusMeters"] = 0.055, ["axialSpanMeters"] = 0.18, ["lateralSpanMeters"] = 0.12,
                ["outputAxes"] = {"L0", "L1", "L2", "R0", "R1", "R2"}, ["normalization"] = "reference_length"},
        },
    },
}
