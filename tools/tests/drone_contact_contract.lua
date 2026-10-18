-- Run with fd_tcode_probe/Scripts on package.path. No Unreal objects required.
package.loaded["fd_tcode.config"] = { game_edition = "playtest-ue5" }
local Config = require("fd_tcode.config")
local Resolver = require("fd_tcode.core.hanime_identity_resolver")
local Contract = require("fd_tcode.core.hanime_motion_contract")
local Catalog = require("fd_tcode.core.skeleton_catalog")
assert(Resolver.participant_slot("DroneA") == "a")
assert(Resolver.participant_slot("DroneB") == "b")
assert(Resolver.participant_slot("Male_A") == "a")
local slots = Resolver.family_slots("AletDrone_Vaginal01").nonhuman_shaggai
assert(#slots == 2 and slots[1] == "a" and slots[2] == "b")
local identity = { hanime_id = "AletDrone_Vaginal01", category = "vaginal" }
local pairs = Contract.contact_pairs(identity)
assert(#pairs == 2)
assert(pairs[1].reference.participantSlot == "a" and pairs[1].target.bone == "M_Gen")
assert(pairs[2].reference.participantSlot == "b" and pairs[2].target.bone == "M_Jaw")
local target = assert(Contract.resolve(Catalog.get("alet-humanoid"), identity))
local frames, bones = {}, {}
for _, frame in ipairs(target.target_frames) do frames[frame.sourceBone] = frame end
for _, bone in ipairs(target.bone_names) do bones[bone] = true end
assert(frames.M_Gen.contactSemantic == "vaginal_origin")
assert(frames.M_Jaw.contactSemantic == "mouth_origin")
assert(bones.M_Gen and bones.M_Jaw and bones.L_LipCorner and bones.R_LipCorner)
Config.game_edition = "demo-ue4.25"
assert(#Contract.contact_pairs(identity) == 0)
assert(Resolver.participant_slot("DroneA") == "generic")
print("Drone contact slots, target landmarks and edition boundary: OK")
