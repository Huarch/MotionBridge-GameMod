-- Execute with Lua/Lupa; production Binding is the module under test.
local next_address = 100
local function object(name,class,world)
    next_address=next_address+1
    local result={name=name,class=class,world=world,address=next_address,valid=true}
    function result:GetAddress() return self.address end
    function result:IsValid() return self.valid end
    function result:GetWorld() return self.world end
    function result:GetFullName() return self.name end
    function result:GetClass()
        return {valid=true,GetFName=function() return {ToString=function() return self.class end} end,
            GetSuperStruct=function() return nil end}
    end
    return result
end
local function list(values)
    return {values=values,GetArrayNum=function(self) return #self.values end,
        ForEach=function(self,callback) for i,v in ipairs(self.values) do callback(i,{get=function() return v end}) end end}
end
local Safe={}
function Safe.is_object(v) return type(v)=="table" and v.valid==true end
function Safe.read(o,k) return pcall(function() return o[k] end) end
function Safe.outer(o) return o and o.outer end
function Safe.object_name(o) return Safe.is_object(o) and o.name or nil end
function Safe.class_name(o) return Safe.is_object(o) and o.class or nil end
local Catalog={}
function Catalog.primary_components_from_actor(actor) return actor.choices or {} end
function Catalog.is_primary_component(component,entry) return component.primary==true and entry~=nil end
package.preload["fd_tcode.core.safe"]=function() return Safe end
package.preload["fd_tcode.core.skeleton_catalog"]=function() return Catalog end
local Binding=require("fd_tcode.core.experiment_binding")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
local function scene(local_controller,count)
    local w=object("world","World");w.world=w
    local room=object("room","A_RoomManager",w)
    function room:IsLocalPlayerController() return local_controller end
    local client=object("client","A_ClientHManager",w);room.ClientHManager=client
    local controller=object("controller","A_ClientHController",w);client.hManager=controller;controller.RoomxManager=room
    local performer=object("performer","A_HPerformer",w);performer.Owner=room;performer.IsMyHPerformer=true
    controller.MyHPerformer=performer
    local actors,components={},{}
    for index=1,count or 2 do
        local actor=object("actor-"..index,"A_CharacterGala",w);actor.Owner=performer
        local component=object("actor-"..index..".Mesh_Main","SkeletalMeshComponent",w)
        component.outer=actor;component.primary=true;component.SkinnedAsset=object("mesh","SkeletalMesh",w)
        function component:IsRegistered() return self.registered ~= false end
        actor.Mesh_Main=component
        local entry={id="galatea-humanoid",role="galatea",functional={}}
        actor.choices={{component=component,entry=entry,role="galatea",property_name="Mesh_Main"}}
        actors[index]=actor;components[index]=component
    end
    performer.AnimInstanceList=list(actors)
    local calls=0
    local registry={ensure=function() calls=calls+1;return true end,items=function() return components end}
    return {world=w,room=room,client=client,controller=controller,performer=performer,actors=actors,components=components,
        registry=registry,call_count=function() return calls end}
end
local function acquire(s)
    Binding.set_active(false);Binding.set_active(true)
    return Binding.sample(s.registry)
end
local s=scene(true,3)
check(Binding.sample(s.registry)==nil,"Closed local gate must refuse all actors")
check(s.call_count()==0,"Closed gate must not inspect discovery candidates")
local identity=acquire(s)
check(identity~=nil and #identity.participant_bindings==3,"All same-rig instances must be admitted independently")
check(identity.binding_source=="local_experiment_instances" and identity.category=="all_contacts","Identity is instance based")
s.performer.AnimID=1234;s.performer.AnimName="Anya Ghast Skorpios"
identity=Binding.sample(s.registry,true)
check(identity.experiment.AnimID==1234 and identity.experiment.AnimName=="Anya Ghast Skorpios",
    "Keep exact AnimID/AnimName as diagnostic metadata")
local with_prop=scene(true,3)
with_prop.actors[3].ItemCharacter=true;with_prop.actors[3].choices={}
local prop_identity=acquire(with_prop)
check(prop_identity and #prop_identity.participant_bindings==2 and #prop_identity.scene_actor_bindings==3,
    "Native item actors remain in scene membership without requiring a character rig")
check(Binding.validate(prop_identity),"Healthy prop membership must not block character sampling")
with_prop.actors[3].ItemCharacter=false
check(not Binding.validate(prop_identity),"A changed item classification invalidates the old group")
check(Binding.sample(with_prop.registry)==nil,"An unmapped contact actor cannot borrow the item exemption")
with_prop.actors[3].ItemCharacter=true
prop_identity=Binding.sample(with_prop.registry)
with_prop.actors[3].Owner=object("foreign performer","A_HPerformer",with_prop.world)
check(not Binding.validate(prop_identity),"A prop must still belong to the same experiment")
with_prop=scene(true,2)
for _,actor in ipairs(with_prop.actors) do actor.ItemCharacter=true;actor.choices={} end
check(acquire(with_prop)==nil,"An item-only group must not emit a contact frame")
identity=acquire(s)
check(Binding.validate(identity),"Fresh local scene must validate")
s.performer.AnimID="unlisted-special";s.performer.CardId=-1
check(Binding.validate(identity),"Card and animation names are not eligibility gates")
s.components[1].visible=false
check(Binding.validate(identity),"Hidden main body remains valid")
check(Binding.sample(s.registry)==identity,"Healthy cached binding must be reused")
s.actors[2].Owner=object("remote","A_HPerformer",s.world)
check(not Binding.validate(identity),"Foreign actor membership must reject the complete frame")
check(Binding.sample(s.registry)==nil,"Missing scope cannot fall back to all registered actors")
s=scene(false);check(acquire(s)==nil,"Remote room cannot become local from IsMyHPerformer alone")
s=scene(true);s.performer.IsMyHPerformer=false;check(acquire(s)==nil,"Remote performer must be rejected")
s=scene(true);s.controller.MyHPerformer=object("old","A_HPerformer",s.world)
check(acquire(s)==nil,"Stale room/performer relationships must be rejected")
s=scene(true);s.controller.RoomxManager=object("other room","A_RoomManager",s.world)
check(acquire(s)==nil,"Current local controller must point back to the same room")
s=scene(true)
s.room.HPerformer=object("unrelated legacy room performer","A_HPerformer",s.world)
s.client.Room=object("unrelated legacy room field","A_RoomManager",s.world)
check(acquire(s)~=nil,"Unpopulated or unrelated legacy fields cannot veto the current Playtest controller graph")
s=scene(true);s.controller.RoomxManager=nil
check(acquire(s)==nil,"Unreadable required relationship must fail closed")
s=scene(true);s.performer.IsMyHPerformer=nil
check(acquire(s)==nil,"An unavailable ownership flag cannot become local")
s=scene(true);s.performer.AnimInstanceList={}
check(acquire(s)==nil,"An unsupported reflected list must wait")
s=scene(true);s.room.IsLocalPlayerController=function() error("unavailable") end
check(acquire(s)==nil,"An unavailable local-controller method cannot be guessed")
s=scene(true);s.components[1].outer=nil
check(acquire(s)==nil,"A primary component must belong to the admitted actor")
s=scene(true)
local simultaneous=scene(true)
local local_items=s.registry.items
s.registry.items=function()
    local items=local_items()
    items[#items+1]=simultaneous.components[1]
    return items
end
check(acquire(s)==nil,"Two verified local scopes must wait instead of choosing one")
s=scene(true);s.actors[1].world=object("other world","World")
check(acquire(s)==nil,"Cross-world actor cannot enter the local scene")
s=scene(true);s.performer.AnimInstanceList=list({s.actors[1],s.actors[1]})
check(acquire(s)==nil,"Duplicate actor list entries must be rejected")
s=scene(true);s.performer.AnimInstanceList=list({})
check(acquire(s)==nil,"An empty actor list is waiting, not no-contact")
s=scene(true,17);check(acquire(s)==nil,"Acquisition must have an explicit actor budget")
s=scene(true)
local fallback=s.components[1]
fallback.IsRegistered=function() error("unavailable reflected method") end
local live_anim=object("current-anim","AnimInstance",s.world);live_anim.outer=fallback
fallback.GetAnimInstance=function() return live_anim end
identity=acquire(s)
check(identity~=nil,"Unavailable registration needs an owned current animation instance")
fallback.GetAnimInstance=function() return nil end
check(not Binding.validate(identity),"Lost fallback readiness must invalidate a cached binding")
check(acquire(s)==nil,"Missing animation instance cannot establish fallback readiness")
fallback.GetAnimInstance=function() return live_anim end;live_anim.outer=s.components[2]
check(acquire(s)==nil,"Borrowed animation instances cannot establish readiness")
live_anim.outer=fallback;live_anim.valid=false
check(acquire(s)==nil,"Destroyed animation instances cannot establish readiness")
live_anim.valid=true;fallback.IsRegistered=function() return false end
check(acquire(s)==nil,"An explicit unregistered result must not use fallback readiness")
fallback.IsRegistered=function() return nil end
check(acquire(s)==nil,"Malformed registration results must still fail closed")
s=scene(true);s.actors[1].choices={}
check(acquire(s)==nil,"Unknown main-body rig cannot be guessed")
s=scene(true)
local helper=object("actor-1.DickCap","SkeletalMeshComponent",s.world);helper.outer=s.actors[1];helper.primary=false
s.actors[1].choices[#s.actors[1].choices+1]={component=helper,entry=s.actors[1].choices[1].entry}
identity=acquire(s);check(identity~=nil and identity.participant_bindings[1].component==s.components[1],"Helpers cannot replace the primary body")
s=scene(true)
local extra=object("actor-1.opacity","SkeletalMeshComponent",s.world);extra.outer=s.actors[1];extra.primary=true
function extra:IsRegistered() return true end
s.actors[1].choices[#s.actors[1].choices+1]={component=extra,entry=s.actors[1].choices[1].entry}
check(acquire(s)==nil,"Two equally valid body components require disambiguation")
s=scene(true);identity=acquire(s);s.components[1].SkinnedAsset=object("changed mesh","SkeletalMesh",s.world)
check(not Binding.validate(identity),"A mesh change invalidates cached rig facts")
local remeshed=Binding.sample(s.registry)
check(remeshed and remeshed.participant_bindings[1].instance_key~=identity.participant_bindings[1].instance_key,"A new mesh must get a fresh wire identity")
Binding.invalidate()
local refreshed=Binding.sample(s.registry)
check(refreshed.participant_bindings[1].instance_key==remeshed.participant_bindings[1].instance_key,"Refreshing a healthy group must retain its concrete instance key")
s=scene(true);identity=acquire(s);s.actors[1].Mesh_Main=object("replacement","SkeletalMeshComponent",s.world)
check(not Binding.validate(identity),"A primary mesh property replacement invalidates old components")
s=scene(true);identity=acquire(s);s.components[1].valid=false
check(not Binding.validate(identity),"Destroyed components cannot yield a valid sample")
s=scene(true);identity=acquire(s);s.components[1].registered=false
check(not Binding.validate(identity),"A deregistered component must invalidate the sample")
s=scene(true);identity=acquire(s);s.components[1].world=object("other world","World")
check(not Binding.validate(identity),"A component must share the admitted world's identity")
s=scene(true);identity=acquire(s);s.components[1].name="renamed old body"
check(not Binding.validate(identity),"A renamed body cannot retain its old stable identity")
s=scene(true);s.components[1].SkinnedAsset=nil;identity=acquire(s)
check(identity~=nil,"Exact primary Blueprint facts support builds without exposed mesh properties")
s.components[1].SkinnedAsset=object("newly visible mesh","SkeletalMesh",s.world)
check(not Binding.validate(identity),"Changed availability of mesh identity requires reacquisition")
s=scene(true);identity=acquire(s);s.performer.AnimInstanceList.values[2]=object("replacement actor","A_CharacterGala",s.world)
check(not Binding.validate(identity),"Participant replacement invalidates cached generation")
s=scene(true);identity=acquire(s)
local peer=scene(false)
Binding.actor_changed(peer.actors[1]);check(Binding.validate(identity),"Remote BeginPlay must not disrupt an admitted local scene")
Binding.actor_changed(s.actors[1]);check(not Binding.validate(identity),"Local lifecycle changes must invalidate cached components")
identity=Binding.sample(s.registry);check(identity~=nil,"A healthy local scene can be reacquired after lifecycle invalidation")
Binding.set_active(false);check(not Binding.validate(identity),"Experiment exit immediately rejects old cached samples")
Binding.set_active(true);check(not Binding.validate(identity),"Reentry cannot revive a previous generation")
s=scene(true);identity=acquire(s)
local stranger=scene(false);local original=s.registry.items
s.registry.items=function() local result=original();result[#result+1]=stranger.components[1];return result end
Binding.invalidate();identity=Binding.sample(s.registry)
check(identity~=nil and #identity.participant_bindings==2,"Remote candidates are excluded from the admitted actor list")
s=scene(true);identity=acquire(s)
local replacement=object("new performer","A_HPerformer",s.world)
replacement.Owner=s.room;replacement.IsMyHPerformer=true
replacement.AnimInstanceList=s.performer.AnimInstanceList
for _,actor in ipairs(s.actors) do actor.Owner=replacement end
s.controller.MyHPerformer=replacement
check(not Binding.validate(identity),"A room's new current performer invalidates the old identity")
-- Discovery may no longer contain old components during a scene replacement.
s.registry.items=function() return {} end
local reacquired=Binding.sample(s.registry)
check(reacquired~=nil and reacquired.scene_scope.performer==replacement,"A cached room can locate its fully revalidated current performer")
check(reacquired.participant_bindings[1].instance_key~=identity.participant_bindings[1].instance_key,"A new performer cannot inherit an old wire identity")
Binding.set_active(false);Binding.set_active(true)
check(Binding.sample(s.registry)==nil,"Exit must discard the cached room as well as the participant list")

-- Exercise the real detector dispatch as well. Legacy identity/manager
-- lookups and global discovery are deliberately unusable in this fixture.
Binding.set_active(false)
s=scene(true)
local clear_count=0
s.registry.clear=function() clear_count=clear_count+1 end
local forbidden=setmetatable({clear=function() end},{__index=function(_,key)
    return function() error("legacy action recognition called: "..key) end
end})
package.preload["fd_tcode.config"]=function() return {all_contact_sampling_enabled=true} end
package.preload["fd_tcode.core.hanime_component_registry"]=function() return s.registry end
package.preload["fd_tcode.core.hanime_hsystem_state"]=function() return forbidden end
package.preload["fd_tcode.core.hanime_identity_resolver"]=function() return forbidden end
package.preload["fd_tcode.core.hanime_motion_contract"]=function() return forbidden end
package.preload["fd_tcode.core.log"]=function() return {info=function() end,warn=function() end,error=function() end} end
FindAllOf=function() error("global discovery is forbidden") end
FindFirstOf=FindAllOf
local detector=require("fd_tcode.core.hanime_detector")
detector.component_discovery_pending=false
check(not detector.sample().active,"Detector must preserve the closed outer local gate")
detector.set_local_action_active(true)
local active=detector.sample()
check(active.active and active.identity.binding_source=="local_experiment_instances","Detector must bypass action-name acquisition for all-contact mode")
local prior=active.identity
s.actors[1].Owner=nil
local missing=detector.sample()
check(not missing.active and missing.state=="waiting","Missing ownership must wait instead of falling back to action matching")
check(not Binding.validate(prior),"A cached 50 Hz producer identity must also reject changed ownership")
local probe=require("fd_tcode.core.generic_hanime_probe")
local stale=probe.sample({active=true,identity=prior})
check(stale==nil,"The actual sampler must refuse stale scope before requesting any bones")
s.actors[1].Owner=s.performer
active=detector.sample();check(active.active,"The current local scene can reacquire without an action ID")
forbidden.resolve=function()
    return {kind="all_contacts",all_contacts=true,role="female",source="fixture",bone_names={"point"},
        preferred_bone_names={"point"},target_frames={{mode="point",sourceBone="point",originBone="point",contactSemantic="right_hand"}},reference_frames={}}
end
Safe.transform_values=function(value) return value end
Safe.is_valid_transform=function(value) return value~=nil end
FName=function(value) return value end
StaticFindObject=function() return setmetatable({valid=true},{__call=function(_,component,name) return component:GetSocketTransform(name) end}) end
local bone_reads=0
local change_during_read=false
for _,component in ipairs(s.components) do
    function component:GetSocketTransform()
        bone_reads=bone_reads+1
        if change_during_read then s.actors[2].Owner=nil end
        return {position={1,2,3},rotation={0,0,0,1}}
    end
end
local complete=probe.sample(active)
check(complete~=nil and complete.participants[1].stable_key:find(active.identity.participant_bindings[1].instance_key,1,true)~=nil,
    "The actual sampler must carry the concrete performer/component/mesh identity onto the wire")
change_during_read=true
local partial,partial_reason=probe.sample(active)
check(bone_reads>0 and partial==nil and partial_reason=="scene_actor_scope_mismatch","A scene change during bone reads must discard the complete sample")
detector.set_local_action_active(false)
check(not detector.sample().active and clear_count==1,"Exit must close output and clear registry bindings")
print("Playtest experiment binding offline checks passed: "..checks)
return checks
