local Safe = require("fd_tcode.core.safe")

local Clock = {}
local statics, real_time_function
local retry_in = 0

-- World real time has a different epoch from the desktop's steady clock.
-- It is only a source clock within a world/session, never a UTC timestamp.
function Clock.capture(sample)
    local participant = sample and sample.participants and sample.participants[1]
    local context = participant and participant.component
    if not Safe.is_object(context) then return nil end
    if not real_time_function then
        -- Reflection may not be ready during startup. Retry about once per
        -- second at 50 Hz, counting only samples with a valid context.
        if retry_in > 0 then
            retry_in = retry_in - 1
            return nil
        end
        retry_in = 49
        if type(StaticFindObject) ~= "function" then return nil end
        local ok, object, fn = pcall(function()
            return StaticFindObject("/Script/Engine.Default__GameplayStatics"),
                StaticFindObject("/Script/Engine.GameplayStatics:GetRealTimeSeconds")
        end)
        if ok and Safe.is_object(object) and Safe.is_object(fn) then
            statics, real_time_function = object, fn
        end
    end
    if not real_time_function then return nil end
    local ok, seconds = pcall(real_time_function, statics, context)
    if not ok or type(seconds) ~= "number" or seconds ~= seconds
        or seconds < 0 or seconds > 9007199254 then return nil end
    return math.floor(seconds * 1000000 + 0.5), "ue_world_real_seconds"
end

return Clock
