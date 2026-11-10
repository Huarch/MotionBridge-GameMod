-- Bounded object mocks exercise the actual production modules.
local next_address,checks=100,0
local function check(value,message) checks=checks+1;assert(value,message) end
local function object(name,class,world,super)
    next_address=next_address+1
    local o={name=name,class=class,world=world,address=next_address,valid=true}
    function o:GetAddress() return self.address end
    function o:GetWorld() return self.world end
    function o:GetOwner() return self.Owner end
    function o:IsRegistered() return self.registered~=false end
    function o:GetClass()
        local function klass(name,parent)
            return {valid=true,GetFName=function() return {ToString=function() return name end} end,
                GetFullName=function() return "BlueprintGeneratedClass /Game/BP/Character/"..name:gsub("_C$","").."."..name end,
                GetSuperStruct=function() return parent and klass(parent) or nil end}
        end
        return klass(self.class,super)
    end
    return o
end
local function array(values,count)
    return {values=values,count=count or #values,GetArrayNum=function(self) return self.count end,
        ForEach=function(self,callback)
            for i=1,self.count do callback(i,{get=function() return self.values[i] end}) end
        end}
end
local Safe={is_object=function(v) return type(v)=="table" and v.valid==true end,
    read=function(o,k) return pcall(function() return o[k] end) end,
    outer=function(o) return o and o.outer end,object_name=function(o) return o and o.name end,
    transform_values=function(v) return v end,is_valid_transform=function(v) return v~=nil end}
local Catalog={match_component=function(c) return c.entry and c.entry.role,c.entry,{} end,
    is_primary_component=function(c) return c.primary==true end}
package.preload["fd_tcode.core.safe"]=function() return Safe end
package.preload["fd_tcode.core.skeleton_catalog"]=function() return Catalog end
local Binding=require("fd_tcode.core.experiment_binding")
local current
FindAllOf=function(class) return class==current.controller.class and current.controllers or {} end
local function scene(state,count,controller_class)
    local s={};s.world=object("world","World");s.world.world=s.world
    s.controller=object("controller",controller_class or "HSceneManager_C",s.world)
    function s.controller:IsLocalPlayerController() return self.local_controller~=false end
    s.player=object("player","LocalPlayer",s.world);s.player.PlayerController=s.controller;s.controller.Player=s.player
    s.animation=object("animation","HAnimManager_C",s.world);s.animation.Owner=s.controller;s.animation.AnimState=state or 1
    s.animation.PrevAnimState=state or 1
    s.group=object("group","CharacterGroupManager_C",s.world);s.group.Owner=s.controller;s.group.CurrentGroup=42
    s.controller.AnimManager=s.animation;s.controller.CharacterGroupManager=s.group
    s.actors,s.components={},{}
    for i=1,count or 2 do
        local actor=object("actor-"..i,"CharacterAlet_C",s.world,"BaseAnimCharacter_C")
        local component=object("actor-"..i..".Mesh","SkeletalMeshComponent",s.world)
        component.outer=actor;component.primary=true;component.SkeletalMesh=object("asset-"..i,"SkeletalMesh",s.world)
        component.entry={id="alet-humanoid",role="female",motion_role="female"}
        actor.BodyParts=array({component});s.actors[i],s.components[i]=actor,component
    end
    local slots={"FemaleAnimInstance","TargetAAnimInstance","TargetBAnimInstance","TargetCAnimInstance"}
    for i,field in ipairs(slots) do s.animation[field]=s.actors[i] end
    s.animation.AnimInstanceList=array(s.actors,4)
    local ensures=0
    s.registry={ensure=function() ensures=ensures+1;return true end,items=function() return s.components end,
        clear=function() end,queue=function() end}
    s.ensure_count=function() return ensures end
    s.controllers={s.controller};current=s
    return s
end
local function acquire(s) current=s;Binding.clear();return Binding.sample(s.registry) end
local s=scene(0)
local identity,reason,state=acquire(s)
check(identity==nil and state=="inactive","Room idle must close the experiment gate")
check(s.ensure_count()==0,"Idle must not discover or sample body components")
s=scene(1,4);identity=acquire(s)
check(identity and #identity.participant_bindings==4,"Preparation must admit all four concrete instances")
check(Binding.validate(identity),"Fresh preparation scope must validate")
check(identity.experiment_requested_state==1 and identity.experiment_playing_state==1,"Preparation diagnostics reflect actual manager states")
s.animation.AnimState=2;s.animation.PrevAnimState=3
check(Binding.validate(identity) and identity.experiment_requested_state==2 and identity.experiment_playing_state==3 and identity.phase=="experiment:3","Cached bindings refresh both diagnostic states without changing identity")
for phase=2,15 do s.animation.AnimState=phase;check(Binding.validate(identity),"Generic active phases must not require action annotations") end
s.animation.AnimID="unlisted-special";check(Binding.validate(identity),"Animation names and IDs are diagnostic only")
s.components[1].visible=false;check(Binding.validate(identity),"Hidden primary bodies must remain eligible")
check(Binding.sample(s.registry)==identity,"Healthy cached scope must be reused")
s.animation.AnimState=0;check(not Binding.validate(identity),"Exit must invalidate a cached 50 Hz identity before bones")
s=scene(1,2,"VRManager_C");check(acquire(s)~=nil,"VR controller class uses its own manager relationships")
s=scene(1,1);check(acquire(s)~=nil,"Optional null slots must not become fabricated actors")
s=scene(1);s.animation.TargetBAnimInstance=object("invalid-null","BaseAnimCharacter_C",s.world);s.animation.TargetBAnimInstance.valid=false
check(acquire(s)==nil,"A destroyed non-null slot cannot be treated as empty")
s=scene(1);s.animation.AnimInstanceList.count=3;check(acquire(s)==nil,"An unsupported slot layout must wait")
s=scene(1);s.animation.TargetAAnimInstance=s.actors[1];check(acquire(s)==nil,"Array and individual interface slots must agree")
s=scene(1);s.animation.AnimInstanceList.values[2]=s.actors[1];s.animation.TargetAAnimInstance=s.actors[1]
check(acquire(s)==nil,"Duplicate live actor slots must be rejected")
s=scene(1);s.controller.local_controller=false;check(acquire(s)==nil,"Remote controllers cannot supply local participants")
s=scene(1);s.player.PlayerController=object("new controller","HSceneManager_C",s.world)
check(acquire(s)==nil,"A stale controller must fail the reciprocal LocalPlayer relationship")
s=scene(1);s.animation.Owner=s.actors[1];check(acquire(s)==nil,"The animation manager must be owned by the local controller")
s=scene(1);s.actors[2].world=object("other world","World");check(acquire(s)==nil,"Cross-world actors must be rejected")
s=scene(1);s.animation.AnimState=1.5;check(acquire(s)==nil,"Malformed state is waiting, never active")
s=scene(1);s.animation.PrevAnimState=0
identity,reason,state=acquire(s)
check(identity==nil and state=="waiting" and s.ensure_count()==0,"A requested active state without live playback is waiting, not no-contact evidence")
s=scene(1);s.animation.PrevAnimState=nil;check(acquire(s)==nil,"Unreadable playback state cannot arm Driven")
s=scene(1);s.controller.Player=nil;check(acquire(s)==nil,"Missing local-player proof cannot fall back to action names")
s=scene(1);local second=scene(1);s.controllers={s.controller,second.controller};check(acquire(s)==nil,"Multiple local scopes cannot choose an arbitrary controller")
s=scene(1);s.components[1].primary=false;check(acquire(s)==nil,"Helper components cannot replace the main body")
local function with_handcuff()
    local result=scene(1,3)
    result.actors[3].class="CharacterHandcuff_C"
    result.actors[3].ItemCharacter=true
    result.components[3].name="actor-3.Mesh_DoubleDildo";result.components[3].entry=nil
    result.components[3].GetNumBones=function() return 1 end
    return result
end
s=with_handcuff();identity=acquire(s)
check(identity and #identity.participant_bindings==2 and #identity.scene_actor_bindings==3,"A verified handcuff attachment stays scoped without becoming a contact actor")
check(Binding.validate(identity),"A valid attachment and complete contact group must validate")
s.components[3].GetNumBones=function() return 2 end
check(Binding.validate(identity),"An unused prop skeleton must not block character sampling")
s.actors[3].ItemCharacter=false
check(not Binding.validate(identity),"A changed prop classification invalidates the scene")
check(acquire(s)==nil,"An unmapped contact actor cannot use the item exclusion")
s=with_handcuff();s.actors[3].class="UnknownActor_C";s.actors[3].ItemCharacter=nil
check(acquire(s)==nil,"An unmarked unknown actor cannot be silently skipped")
for _,class in ipairs({"CharacterChair_C","CharacterDoubleDildo_C","CharacterWorkshopArm_C","CharacterWorkshopArm2_C"}) do
    s=with_handcuff();s.actors[3].class=class;s.actors[3].BodyParts=nil
    check(acquire(s)~=nil,"An explicitly marked scene item needs no body or bone mapping: "..class)
end
s=with_handcuff();s.actors[1].ItemCharacter=true
check(acquire(s)==nil,"The primary experiment slot must remain a contact actor")
s=with_handcuff();identity=acquire(s);s.actors[3].world=object("foreign world","World")
check(not Binding.validate(identity),"Items retain the current experiment's world and slot checks")
s=with_handcuff();identity=acquire(s);table.remove(identity.participant_bindings)
check(not Binding.validate(identity),"An attachment must not conceal a missing contact participant")
s=scene(1);s.actors[1].BodyParts=array({});check(acquire(s)==nil,"The chosen body must be in the actor's current BodyParts")
s=scene(1)
local fallback_component=s.components[1]
fallback_component.IsRegistered=function() error("attempt to call a TrivialObject value") end
local anim=object("animation-instance","AnimInstance",s.world);anim.outer=fallback_component
fallback_component.GetAnimInstance=function() return anim end
identity=acquire(s)
check(identity~=nil,"Demo's unavailable registration API requires a current owned animation instance")
fallback_component.GetAnimInstance=function() return nil end
check(not Binding.validate(identity),"An unavailable animation instance must close the fallback readiness gate")
check(acquire(s)==nil,"Missing readiness proof must not admit a component")
anim.outer=s.components[2];fallback_component.GetAnimInstance=function() return anim end
check(acquire(s)==nil,"A borrowed animation instance cannot prove component readiness")
anim.outer=fallback_component;anim.valid=false
check(acquire(s)==nil,"A destroyed animation instance cannot prove component readiness")
anim.valid=true;fallback_component.IsRegistered=function() return false end
check(acquire(s)==nil,"An explicit unregistered result must not use the fallback")
fallback_component.IsRegistered=function() return nil end
check(acquire(s)==nil,"A malformed registration result must fail closed")
s=scene(1);identity=acquire(s);s.components[1].registered=false;check(not Binding.validate(identity),"Unregistered components invalidate the sample")
s=scene(1);identity=acquire(s);s.actors[1].BodyParts=array({s.components[2]});check(not Binding.validate(identity),"A body replacement cannot leave the old component bound")
s=scene(1);identity=acquire(s);s.components[1].SkeletalMesh=object("new mesh","SkeletalMesh",s.world)
check(not Binding.validate(identity),"Mesh replacement invalidates cached rig facts")
local replaced=Binding.sample(s.registry)
check(replaced.participant_bindings[1].instance_key~=identity.participant_bindings[1].instance_key,"New meshes require new wire identities")
Binding.clear();check(not Binding.validate(replaced),"World/cache reset invalidates the previous generation")
s=scene(1);identity=acquire(s);s.group.CurrentGroup=43
check(not Binding.validate(identity),"Changing the current group invalidates the prior scene generation")
replaced=Binding.sample(s.registry)
check(replaced and replaced.participant_bindings[1].instance_key~=identity.participant_bindings[1].instance_key,"A new group cannot inherit prior contact history on reused actors")

-- Real detector dispatch and real bone sampler; legacy name paths must throw.
s=with_handcuff()
local forbidden=setmetatable({clear=function() end},{__index=function(_,key) return function() error("legacy path called: "..key) end end})
package.preload["fd_tcode.config"]=function() return {all_contact_sampling_enabled=true} end
package.preload["fd_tcode.core.hanime_component_registry"]=function() return s.registry end
package.preload["fd_tcode.core.hanime_hsystem_state"]=function() return forbidden end
package.preload["fd_tcode.core.hanime_identity_resolver"]=function() return forbidden end
package.preload["fd_tcode.core.hanime_motion_contract"]=function() return forbidden end
package.preload["fd_tcode.core.log"]=function() return {info=function() end,warn=function() end} end
Binding.clear()
local detector=require("fd_tcode.core.hanime_detector")
local active=detector.sample()
check(active.active and active.identity.binding_source=="demo_local_experiment_instances","All-contact detector must bypass all action-name recognition")
forbidden.resolve=function()
    return {all_contacts=true,kind="all_contacts",role="female",source="fixture",bone_names={"point"},
        preferred_bone_names={"point"},target_frames={{mode="point",sourceBone="point",originBone="point",contactSemantic="right_hand"}},reference_frames={}}
end
FName=function(v) return v end
local reads,change=0,nil
for _,c in ipairs(s.components) do
    function c:GetSocketTransform()
        reads=reads+1
        if change=="exit" then s.animation.AnimState=0
        elseif change=="slots" then s.animation.TargetAAnimInstance=nil
        elseif change=="body" then s.actors[2].BodyParts=array({}) end
        return {position={1,2,3},rotation={0,0,0,1}}
    end
end
local probe=require("fd_tcode.core.generic_hanime_probe")
local sample=probe.sample(active)
check(sample and #sample.participants==2,"The actual sampler must read both contact actors while retaining the verified attachment in scene scope")
check(#active.identity.scene_actor_bindings==3,"The sampler must not discard attachment scope validation")
s.actors[3].ItemCharacter=false
check(probe.sample(active)==nil,"A changed item classification must invalidate the whole sample")
s.actors[3].ItemCharacter=true
check(sample.participants[1].stable_key:find(active.identity.participant_bindings[1].instance_key,1,true)~=nil,"Wire identity must preserve the concrete scene instance")
change="body"
check(probe.sample(active)==nil,"Body replacement during a read must discard the complete sample")
s.actors[2].BodyParts=array({s.components[2]})
change="slots"
check(probe.sample(active)==nil,"Membership changing during a read must discard the complete sample")
s.animation.TargetAAnimInstance=s.actors[2]
change="exit"
local partial=probe.sample(active)
check(reads>0 and partial==nil,"An exit during bone reads must discard the complete sample")
reads=0;check(probe.sample(active)==nil and reads==0,"The next sample must reject exited scope before any bone reads")
detector.clear_cache();check(not detector.sample().active,"An idle controller cannot reopen the gate from cached actors")
print("Demo experiment binding offline checks passed: "..checks)
