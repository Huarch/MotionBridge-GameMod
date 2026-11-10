"""Exercise the real catalog and experiment binder for every Playtest rig.

Checks native actor aliases, both body modes, and the game's display MainMesh.
Unreal reflection and physical device behavior are outside this test.
"""
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().scripts = (ROOT / 'fd_tcode_probe/Scripts').as_posix()
lua.execute(r'''
package.path=scripts..'/?.lua;'..package.path
package.preload['fd_tcode.config']=function() return {game_edition='playtest-ue5',all_contact_sampling_enabled=true} end
local Safe={}
function Safe.is_object(o) return type(o)=='table' and o.valid==true end
function Safe.read(o,k) return pcall(function() return o[k] end) end
function Safe.outer(o) return o and o.outer end
function Safe.object_name(o) return Safe.is_object(o) and o.name end
function Safe.class_name(o) return Safe.is_object(o) and o.class end
function Safe.value_text(o) return tostring(o) end
package.preload['fd_tcode.core.safe']=function() return Safe end
local Catalog=require('fd_tcode.core.skeleton_catalog')
local Binding=require('fd_tcode.core.experiment_binding')
local Rigs=require('fd_tcode.data.contact_reference_rig_catalog')
local Bodies=require('fd_tcode.data.nonhuman_component_binding_data')['playtest-ue5']
local address=0
local function object(name,class,world)
    address=address+1
    local o={valid=true,name=name,class=class,address=address,world=world}
    function o:GetAddress() return self.address end
    function o:GetWorld() return self.world end
    function o:GetClass() return {valid=true,GetFName=function() return {ToString=function() return self.class end} end,GetSuperStruct=function() return nil end} end
    return o
end
local count=0
for _,rig in ipairs(Rigs.catalogEntries) do
    local facts=assert(Bodies[rig.monsterDirectory],rig.id)
    local entry=assert(Catalog.by_id[rig.id])
    assert(not entry.allow_asset_primary and #entry.primary_component_names==2,rig.id)
    for active=1,2 do
        local world=object('world','World');world.world=world
        local room=object('room','A_RoomManager',world)
        function room:IsLocalPlayerController() return true end
        local client=object('client','A_ClientHManager',world);room.ClientHManager=client
        local controller=object('controller','A_ClientHController',world);client.hManager=controller;controller.RoomxManager=room
        local performer=object('performer','A_HPerformer',world);performer.Owner=room;performer.IsMyHPerformer=true;controller.MyHPerformer=performer
        local actor=object(facts.ownerClass..' /Game/Room.'..facts.ownerClass..'_123',facts.ownerClass,world);actor.Owner=performer
        local components={}
        for index,name in ipairs(facts.componentNames) do
            local body=object(actor.name..'.'..name,'SkeletalMeshComponent',world);body.outer=actor
            local anim=object(name..'-anim',index==active and facts.animBlueprintClasses[1] or 'InactiveBody_C',world);anim.outer=body
            function body:IsRegistered() return true end
            function body:GetAnimInstance() return anim end
            actor[name]=body;components[index]=body
        end
        local helper=object(actor.name..'.DickCap','SkeletalMeshComponent',world);helper.outer=actor
        actor.DickCap=helper
        assert(not Catalog.is_primary_component(helper,entry),rig.id)
        local choices=Catalog.primary_components_from_actor(actor)
        assert(#choices==2,rig.id..' must resolve both native body fields')
        performer.AnimInstanceList={GetArrayNum=function() return 1 end,ForEach=function(_,callback) callback(1,{get=function() return actor end}) end}
        local registry={ensure=function() return true end,items=function() return {components[active]} end}
        Binding.set_active(false);Binding.set_active(true)
        local identity,reason=Binding.sample(registry)
        assert(identity,rig.id..': '..tostring(reason))
        assert(identity.participant_bindings[1].component==components[active],rig.id..' selected wrong body')
        assert(Binding.validate(identity),rig.id)
        local other=components[3-active]
        local ambiguous=object('second-current-anim',facts.animBlueprintClasses[1],world);ambiguous.outer=other
        function other:GetAnimInstance() return ambiguous end
        Binding.invalidate()
        assert(Binding.sample(registry)==nil,rig.id..' must refuse two active primary bodies')
        local display_component=object('display','ChildActorComponent',world);display_component.outer=actor
        local display=object('display-child','A_CharacterDisplayComp',world)
        display_component.ChildActor=display;actor.DisplayCom=display_component
        display.Parent=actor;display.MainMesh=components[active]
        local selected,display_reason=Binding.sample(registry)
        assert(selected,rig.id..': '..tostring(display_reason))
        assert(selected.participant_bindings[1].component==components[active],rig.id..' ignored display MainMesh')
        assert(Binding.validate(selected),rig.id)
        display.MainMesh=other
        local valid,reason=Binding.validate(selected)
        assert(not valid and reason=='scene_display_primary_changed',rig.id..' retained stale display source')
        Binding.invalidate()
        local replaced=assert(Binding.sample(registry))
        assert(replaced.participant_bindings[1].component==other,rig.id..' failed to follow MainMesh change')
        display.Parent=performer
        assert(not Binding.validate(replaced),rig.id..' accepted foreign display parent')
        Binding.invalidate();assert(Binding.sample(registry)==nil,rig.id)
        display.Parent=actor;display.MainMesh=helper
        assert(Binding.sample(registry)==nil,rig.id..' accepted auxiliary display MainMesh')
        display.MainMesh=components[active];display.world=object('foreign-world','World')
        assert(Binding.sample(registry)==nil,rig.id..' accepted foreign display world')
        display.world=world;display.MainMesh=nil
        local asset=object('same-rig-asset','SkeletalMesh',world)
        for _,body in ipairs(components) do body.SkeletalMesh=asset end
        local instances={components[active]:GetAnimInstance(),other:GetAnimInstance()}
        actor.AnimInsts={GetArrayNum=function() return #instances end,ForEach=function(_,callback)
            for i,v in ipairs(instances) do callback(i,{get=function() return v end}) end
        end}
        local grouped=assert(Binding.sample(registry))
        assert(grouped.participant_bindings[1].component==components[active],rig.id..' ignored native animation order')
        assert(Binding.validate(grouped),rig.id)
        local foreign_body=object('foreign-body','SkeletalMeshComponent',world);foreign_body.outer=performer
        local foreign=object('foreign-anim',facts.animBlueprintClasses[1],world);foreign.outer=foreign_body
        function foreign_body:GetAnimInstance() return foreign end
        instances[3]=foreign
        assert(not Binding.validate(grouped),rig.id..' accepted foreign animation registration')
        Binding.invalidate();assert(Binding.sample(registry)==nil,rig.id)
        instances[3]=nil
        grouped=assert(Binding.sample(registry))
        other.SkeletalMesh=object('foreign-asset','SkeletalMesh',world)
        assert(not Binding.validate(grouped),rig.id..' accepted unrelated second mesh')
        Binding.invalidate();assert(Binding.sample(registry)==nil,rig.id)
        other.SkeletalMesh=asset
        instances={instances[2]}
        assert(Binding.sample(registry)==nil,rig.id..' accepted unregistered primary animation')
        instances={components[active]:GetAnimInstance(),other:GetAnimInstance()}
        local registered=assert(Binding.sample(registry))
        instances={instances[2],instances[1]}
        assert(not Binding.validate(registered),rig.id..' ignored native animation group replacement')
        Binding.invalidate()
        local reordered=assert(Binding.sample(registry))
        assert(reordered.participant_bindings[1].component==other,rig.id..' ignored reordered native group')
        display.MainMesh=helper
        assert(not Binding.validate(reordered),rig.id..' ignored newly assigned display MainMesh')
        Binding.invalidate();assert(Binding.sample(registry)==nil,rig.id..' ignored contradictory display MainMesh')
    end
    count=count+1
end
assert(count==18)
print('Playtest native primary binding passed: '..count..' rigs, both body modes, display source changes and invalid relationships')
''')
