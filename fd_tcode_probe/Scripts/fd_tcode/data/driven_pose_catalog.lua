-- Native root/gen bones from the edition-specific unpacked reference skeletons.
-- These are real sampled bones for an application-owned virtual reference;
-- no synthetic UE actor, action name or physical contact is declared here.
return {
    edition = "playtest-ue5",
    poses = {
        ["alet-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["erika-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["anya-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["ada-humanoid"] = {rootBone="root",targetBone="gen",upAxis="+local_y",rightAxis="+local_x"},
        ["galatea-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["talon-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["celia-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["elizabeth-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["juzi-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["yanshi-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
    },
}
