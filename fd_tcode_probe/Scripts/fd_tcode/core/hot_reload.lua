local HotReload = {
    active = false,
    generation = 0,
    last_error = nil,
    last_report = nil,
}

local function copy_table(destination, source)
    for key in pairs(destination) do
        destination[key] = nil
    end
    for key, value in pairs(source) do
        destination[key] = value
    end
end

local function snapshot_table(source)
    local result = {}
    for key, value in pairs(source) do
        result[key] = value
    end
    return result
end

local function traceback(message)
    if debug ~= nil and type(debug.traceback) == "function" then
        return debug.traceback(tostring(message), 2)
    end
    return tostring(message)
end

local function restore(checkpoint)
    for index = #checkpoint, 1, -1 do
        local item = checkpoint[index]
        copy_table(item.identity, item.values)
        package.loaded[item.name] = item.identity
    end
end

function HotReload.reload_modules(module_names)
    if package == nil or type(package.loaded) ~= "table" then
        return false, nil, "package.loaded is unavailable"
    end
    if HotReload.active then
        return false, nil, "a hot reload is already in progress"
    end

    HotReload.active = true
    HotReload.last_error = nil
    local checkpoint = {}
    local seen = {}
    local report = { reloaded = 0, skipped = 0, modules = {} }

    for _, module_name in ipairs(module_names or {}) do
        if type(module_name) == "string" and not seen[module_name] then
            seen[module_name] = true
            local current = package.loaded[module_name]
            if type(current) == "table" then
                checkpoint[#checkpoint + 1] = {
                    name = module_name,
                    identity = current,
                    values = snapshot_table(current),
                }
            else
                report.skipped = report.skipped + 1
            end
        end
    end

    for _, item in ipairs(checkpoint) do
        package.loaded[item.name] = nil
        local ok, replacement = xpcall(function()
            return require(item.name)
        end, traceback)
        if not ok or type(replacement) ~= "table" then
            package.loaded[item.name] = item.identity
            restore(checkpoint)
            local detail = ok and ("module returned " .. type(replacement)) or tostring(replacement)
            HotReload.last_error = item.name .. ": " .. detail
            HotReload.active = false
            return false, report, HotReload.last_error
        end
        copy_table(item.identity, replacement)
        package.loaded[item.name] = item.identity
        report.reloaded = report.reloaded + 1
        report.modules[#report.modules + 1] = item.name
    end

    HotReload.generation = HotReload.generation + 1
    report.generation = HotReload.generation
    HotReload.last_report = report
    HotReload.active = false
    return true, report, nil
end

function HotReload.status()
    return {
        generation = HotReload.generation,
        active = HotReload.active,
        last_error = HotReload.last_error,
        last_report = HotReload.last_report,
    }
end

return HotReload