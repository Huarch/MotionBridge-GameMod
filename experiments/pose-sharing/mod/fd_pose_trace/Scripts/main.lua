-- Opt-in read-only Playtest trace. Shared callbacks remain inert while disabled.
local dir=assert(debug.getinfo(1,'S').source:gsub('^@',''):match('^(.*[/\\])'))
local function log(s) print('[FD-PoseTrace] '..tostring(s)..'\n') end
if not package or not package.loadlib or not RegisterKeyBind or not ExecuteInGameThread or not FindAllOf then log('DISABLED: required APIs missing');return end
local appearance=io.open(dir..'appearance_probe.lua','rb')
if appearance then appearance:close();local ok,e=pcall(dofile,dir..'appearance_probe.lua');if not ok then log('appearance loader: '..tostring(e))end end
local initialized,control,processToken,recording=false,nil,nil,false
local count=0
local function nonce() count=count+1;return tostring(os.time())..'-'..tostring(count) end
local function valid(o)local ok,v=pcall(function()return o and o:IsValid() end);return ok and v==true end
local function addr(o)if not valid(o)then return 0 end;local ok,a=pcall(function()return o:GetAddress()end);return ok and type(a)=='number' and a or 0 end
local function anchor()
    local ok,list=pcall(FindAllOf,'A_ClientHPreviewManager');if not ok or type(list)~='table'then return nil end
    local selected,world
    for _,o in ipairs(list)do if valid(o)then
        local good,n=pcall(function()return o:GetFullName()end)
        local wgood,w=pcall(function()return o:GetWorld()end)
        if good and not n:find('Default__',1,true)and wgood and valid(w)then if selected then return nil end;selected=o;world=w end
    end end
    if selected then return addr(selected),addr(world) end
end
local function status(fn)
    local path=dir..'trace-status.txt';local f=io.open(path,'rb');if f then f:close();if not os.remove(path)then return nil,'stale status cannot be removed'end end
    local ok,e=pcall(fn);if not ok then return nil,e end
    f=io.open(path,'rb');if not f then return nil,'native status missing'end;local data=f:read(1025);f:close();if type(data)~='string'then return nil,'native status empty'end;if #data>1024 then return nil,'native status too long'end
    local pid,created,active,rows,dropped,why,token=data:match('^FDPTRACE1 (%d+) (%x+) ([01]) (%d+) (%d+) ([%w_]+) ([%w_-]+)%s*$')
    if not pid then return nil,'invalid native status'end
    local identity=pid..':'..created;if processToken and processToken~=identity then return nil,'process identity changed'end;processToken=identity
    recording=active=='1';return {active=recording,reason=why,nonce=token,rows=rows,dropped=dropped}
end
local function load()
    if initialized then return true end
    local init,e=package.loadlib(dir..'fd_pose_trace.dll','trace_init');if not init then log(e);return false end
    local response,problem=status(init);if not response or response.reason:find('unsupported',1,true)then log(problem or response.reason);return false end
    control,e=package.loadlib(dir..'fd_pose_trace.dll','trace_control');if not control then log(e);return false end
    initialized=true;return true
end
local function request(action,token,m,w)
    local f,e=io.open(dir..'trace-request.txt','wb');if not f then log(e);return false end
    f:write(string.format('FDPTRACE1 %s %s %x %x\n',action,token,m or 0,w or 0));f:close()
    local r,problem=status(control);if not r or r.nonce~=token then log(problem or 'native request mismatch');return false end
    log(r.reason..'; rows='..r.rows..'; dropped='..r.dropped);return r.active
end
RegisterKeyBind(Key.F6,{ModifierKey.CONTROL,ModifierKey.ALT},function()ExecuteInGameThread(function()
    if not load()then return end
    local m,w;if not recording then m,w=anchor();if not m or m==0 or w==0 then log('DISABLED: one stable experiment preview manager/world is required');return end end
    request(recording and 'stop'or'start',nonce(),m,w)
end)end)
RegisterKeyBind(Key.F7,{ModifierKey.CONTROL,ModifierKey.ALT},function()ExecuteInGameThread(function()
    if not initialized or not recording then log('Sampling requires active trace');return end
    local token=nonce();if request('sample',token)and type(FD_POSE_APPEARANCE_SAMPLE)=='function'then local ok,e=pcall(FD_POSE_APPEARANCE_SAMPLE,token);if not ok then log('appearance sample: '..tostring(e))end end
end)end)
log('DISABLED. Ctrl+Alt+F6 toggles trace in stable experiment UI; Ctrl+Alt+F7 samples.')
