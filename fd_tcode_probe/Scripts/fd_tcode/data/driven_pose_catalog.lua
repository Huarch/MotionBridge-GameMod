-- Native root/gen bones from the edition-specific unpacked reference skeletons.
-- These are real sampled bones for an application-owned virtual reference;
-- no synthetic UE actor, action name or physical contact is declared here.
return {
    edition = "demo-ue4.25",
    poses = {
        ["alet-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["erika-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
        ["anya-humanoid"] = {rootBone="Master",targetBone="M_Gen",upAxis="+local_y",rightAxis="-local_x"},
    },
}
