-- Edition-scoped actor/component declarations. Demo facts are from its
-- Blueprint exports; Playtest native property names are decoded from its
-- current UE5.7 mapping. Body alternatives exclude DickCap/POV helpers.
return {
    ["demo-ue4.25"] = {
        ["Byakhee"] = {
            ownerClass = "CharacterByakhee_C",
            templateName = "Mesh_Byakhee_GEN_VARIABLE",
            componentName = "Mesh_Byakhee",
        },
        ["DeepOne"] = {
            ownerClass = "CharacterDeepOne_C",
            templateName = "Mesh_DeepOne_GEN_VARIABLE",
            componentName = "Mesh_DeepOne",
        },
        ["ElderThingSupplemental"] = {
            ownerClass = "CharacterElderThing_C",
            templateName = "Mesh_ElderThing_GEN_VARIABLE",
            componentName = "Mesh_ElderThing",
        },
        ["Ghast"] = {
            ownerClass = "CharacterGhast_C",
            templateName = "Mesh_Ghast_GEN_VARIABLE",
            componentName = "Mesh_Ghast",
        },
        ["Hound"] = {
            ownerClass = "CharacterHound_C",
            templateName = "Mesh_Hound_GEN_VARIABLE",
            componentName = "Mesh_Hound",
        },
        ["Lloigor"] = {
            ownerClass = "CharacterLloigor_C",
            templateName = "Mesh_Lloigor_GEN_VARIABLE",
            componentName = "Mesh_Lloigor",
        },
        -- Demo uses its generic Drone actor for the Shaggai animation family.
        ["ShaggaiSupplemental"] = {
            ownerClass = "CharacterDrone_C",
            templateName = "Mesh_Drone_GEN_VARIABLE",
            componentName = "Mesh_Drone",
        },
        ["SkorpiosSupplemental"] = {
            ownerClass = "CharacterSkorpion_C",
            templateName = "Mesh_Skorpios_Crawler_GEN_VARIABLE",
            componentName = "Mesh_Skorpios_Crawler",
        },
        ["Sylph"] = {
            ownerClass = "CharacterSylph_C",
            templateName = "Mesh_Sylph_GEN_VARIABLE",
            componentName = "Mesh_Sylph",
        },
        ["Tentacle"] = {
            ownerClass = "CharacterTentacle_C",
            templateName = "Mesh_Tentacle_GEN_VARIABLE",
            componentName = "Mesh_Tentacle",
        },
    },
    ["playtest-ue5"] = {
        -- Current UE5.7 mapping: exact native actor fields. Rendering may
        -- animate both bodies; source selection checks the native AnimInsts group.
        ["DeepOne"] = {ownerClass="A_CharacterDeepOne", componentName="Mesh_DeepOne",
            componentNames={"Mesh_DeepOne", "Mesh_DeepOne_opacity"}, animBlueprintClasses={"AMBP_DeepOne_C"}},
        ["ElderThing"] = {ownerClass="A_CharacterElderThing", componentName="Mesh_ElderThing",
            componentNames={"Mesh_ElderThing", "Mesh_ElderThing_opacity"}, animBlueprintClasses={"AMBP_ElderThing_C"}},
        ["FlyCreature"] = {ownerClass="A_CharacterByakhee", componentName="Mesh_Byakhee",
            componentNames={"Mesh_Byakhee", "Mesh_Byakhee_opacity"}, animBlueprintClasses={"AMBP_Byakhee_C"}},
        ["Ghast"] = {ownerClass="A_CharacterGhast", componentName="Mesh_Ghast",
            componentNames={"Mesh_Ghast", "Mesh_Ghast_opacity"}, animBlueprintClasses={"AMBP_Ghast_C"}},
        ["Ghoul"] = {ownerClass="A_CharacterGhoul", componentName="Mesh_Ghoul",
            componentNames={"Mesh_Ghoul", "Mesh_Ghoul_opacity"}, animBlueprintClasses={"AMBP_Ghoul_C"}},
        ["GreatRaceofYith"] = {ownerClass="A_CharacterTentacle", componentName="Mesh_Tentacle",
            componentNames={"Mesh_Tentacle", "Mesh_Tentacle_Opacity"}, animBlueprintClasses={"AMBP_Tentacle_C"}},
        ["guge"] = {ownerClass="A_CharacterGuge", componentName="Mesh_Guge",
            componentNames={"Mesh_Guge", "Mesh_Gug_opacity"}, animBlueprintClasses={"AMBP_Gug_C"}},
        ["Hippocamp_1"] = {ownerClass="A_CharacterHippocamp", componentName="Mesh_Hippocamp",
            componentNames={"Mesh_Hippocamp", "Mesh_Hippocamp_opacity"}, animBlueprintClasses={"AMBP_Hippocamp_C"}},
        ["Hound"] = {ownerClass="A_CharacterHound", componentName="Mesh_Hound",
            componentNames={"Mesh_Hound", "Mesh_Hound_opacity"}, animBlueprintClasses={"AMBP_Hound_HAnim_C"}},
        ["Lloigor"] = {ownerClass="A_CharacterLloigor", componentName="Mesh_Lloigor",
            componentNames={"Mesh_Lloigor", "Mesh_Lloigor_opacity"}, animBlueprintClasses={"AMBP_Lloigor_C"}},
        ["Migo_2"] = {ownerClass="A_CharacterMigowarrior", componentName="Mesh_Migowarrior",
            componentNames={"Mesh_Migowarrior", "Mesh_Migowarrior_opacity"}, animBlueprintClasses={"AMBP_Migo_warrior_C"}},
        ["RevenantOfSaaitii_1"] = {ownerClass="A_CharacterSaaitii", componentName="Mesh_Saaitii",
            componentNames={"Mesh_Saaitii", "Mesh_Saaitii_opacity"}, animBlueprintClasses={"AMBP_Saaitii_C"}},
        ["Shaggai"] = {ownerClass="A_CharacterDrone", componentName="Mesh_Drone",
            componentNames={"Mesh_Drone", "Mesh_Drone_opacity"}, animBlueprintClasses={"AMBP_Drone_C"}},
        ["Shantak"] = {ownerClass="A_CharacterShantak", componentName="Mesh_Shantak",
            componentNames={"Mesh_Shantak", "Mesh_Shantak_opacity"}, animBlueprintClasses={"AMBP_Shantak_C"}},
        ["Skorpios"] = {ownerClass="A_CharacterSkorpion", componentName="Mesh_Skorpios_Crawler",
            componentNames={"Mesh_Skorpios_Crawler", "Mesh_Skorpios_Crawler_Opacity"}, animBlueprintClasses={"AMBP_Skorpios_C"}},
        ["Sylph"] = {ownerClass="A_CharacterSylph", componentName="Mesh_Sylph",
            componentNames={"Mesh_Sylph", "Mesh_Sylph_Opacity"}, animBlueprintClasses={"AMBP_Sylph_C"}},
        ["TchoTcho"] = {ownerClass="A_CharacterTchoTcho", componentName="Mesh_TchoTcho",
            componentNames={"Mesh_TchoTcho", "Mesh_TchoTcho_opacity"}, animBlueprintClasses={"AMBP_TchoTcho_C"}},
        ["yeyan"] = {ownerClass="A_CharacterNightgaunt", componentName="Mesh_Nightgaunt",
            componentNames={"Mesh_Nightgaunt", "Mesh_Nightgaunt_opacity"}, animBlueprintClasses={"AMBP_nightgaunt_C"}},
    },
}
