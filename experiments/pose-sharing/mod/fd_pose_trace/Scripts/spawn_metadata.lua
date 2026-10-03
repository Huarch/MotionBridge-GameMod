-- Integration-only metadata reader. No startup work, hook, game function, or setter.
-- Caller must invoke on the game thread AFTER matching native build/world guards.
local M = {}
local paths = {
    '/Script/Angelscript.A_ClientHPreviewGroup',
    '/Script/Angelscript.A_HPerformer',
    '/Script/Angelscript.A_BaseAnimCharacter',
    '/Script/Angelscript.A_ClientHPreviewManager',
}
local wanted = {CharacterList=true, AnimInstanceList=true, FemaleAnimInstance=true,
    TargetAAnimInstance=true, TargetBAnimInstance=true, TargetCAnimInstance=true,
    CardID=true, PlayerID=true, Character=true, PreviewActor=true, IsMy=true,
    bIsMy=true, Owner=true}
local function text(v)
    if type(v) ~= 'string' or #v > 1024 then error('invalid metadata name') end
    return v
end
function M.collect(guard)
    if type(guard) ~= 'function' or guard() ~= true then
        error('matching build, process, game thread, world and nonce guard required')
    end
    local out={schema='fd-reflected-spawn-layout/v1', classes={}, metadata_only=true,
        actor_values_read=false, original_primary_proven=false, runtime_replacement_verified=false}
    for _,path in ipairs(paths) do
        local entry={path=path, properties={}}
        local ok,e=pcall(function()
            local cls=StaticFindObject(path)
            if not cls or not cls:IsValid() then error('class unavailable') end
            local full=text(cls:GetFullName())
            if full:match('^%S+ (.+)$')~=path then error('class path mismatch') end
            entry.full_name=full
            local visited=0
            local declaring=cls
            local seen={}
            local levels=0
            while declaring and declaring:IsValid() do
                levels=levels+1
                if levels>32 then error('superclass iteration budget exceeded') end
                local declaring_name=text(declaring:GetFullName())
                if seen[declaring_name] then error('cyclic superclass metadata') end
                seen[declaring_name]=true
                declaring:ForEachProperty(function(prop)
                visited=visited+1
                if visited>512 then error('property iteration budget exceeded') end
                local name=text(prop:GetFName():ToString())
                if wanted[name] then
                    local off=prop:GetOffset_Internal()
                    if type(off)~='number' or off%1~=0 or off<0 or off>1048576 then
                        error('invalid reflected property offset')
                    end
                    local row={name=name, offset=off, full_name=text(prop:GetFullName()),
                        declaring_type=declaring_name,
                        type=text(prop:GetClass():GetFName():ToString())}
                    if row.type=='ArrayProperty' then
                        row.inner_type=text(prop:GetInner():GetClass():GetFName():ToString())
                    end
                    table.insert(entry.properties,row)
                end
                end)
                declaring=declaring:GetSuperStruct()
            end
            entry.superclass_levels=levels
            entry.status='read'
        end)
        if not ok then entry.status='rejected'; entry.error=tostring(e):sub(1,250) end
        table.insert(out.classes,entry)
    end
    return out
end
return M
