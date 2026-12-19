local TARGET_MOD = "fd_tcode_probe"

local function trigger_path()
    if debug == nil or type(debug.getinfo) ~= "function" then
        return nil
    end
    local info = debug.getinfo(1, "S")
    local source = info and info.source or ""
    if string.sub(source, 1, 1) ~= "@" then
        return nil
    end
    local normalized = string.gsub(string.sub(source, 2), "\\", "/")
    local mods_dir = string.match(normalized, "^(.+/)fd_tcode_reloader/Scripts/main%.lua$")
    if not mods_dir then
        return nil
    end
    return mods_dir .. TARGET_MOD .. "/Scripts/reload-trigger.txt"
end

RegisterKeyBind(Key.F10, function()
    local path = trigger_path()
    if not path then
        print(string.format("[FD-TCode-Reload] unable to resolve trigger path for %s\n", TARGET_MOD))
        return
    end
    local handle, err = io.open(path, "wb")
    if not handle then
        print(string.format("[FD-TCode-Reload] failed to write trigger for %s: %s\n", TARGET_MOD, tostring(err)))
        return
    end
    handle:write(string.format("f10-%d-%d\n", os.time(), math.floor((os.clock() or 0) * 1000)))
    handle:close()
    print(string.format("[FD-TCode-Reload] signaled in-process reload for %s\n", TARGET_MOD))
end)

print(string.format("[FD-TCode-Reload] F10 in-process trigger broker ready for %s\n", TARGET_MOD))
