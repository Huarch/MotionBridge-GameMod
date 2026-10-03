-- Register optional read-only appearance sampler; no getter runs at startup.
local source=debug.getinfo(1,'S').source:gsub('^@','')
local dir=assert(source:match('^(.*[/\\])'))
dofile(dir..'appearance.lua').open(dir,function(s)print('[FD-PoseAppearance] '..tostring(s)..'\n')end)
