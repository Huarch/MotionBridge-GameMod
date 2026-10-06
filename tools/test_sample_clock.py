"""Check source-clock reflection arguments and unavailable-clock fallback.

Mocks only; this is not evidence that a particular game build exposes the API.
"""
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[2]
for edition in ("fallen-doll-demo", "fallen-doll-playtest"):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r'''
        seconds = .123456
        calls = 0
        statics = {}
        context = {}
        package.preload['fd_tcode.core.safe'] = function()
            return {is_object=function(v) return v ~= nil end}
        end
        StaticFindObject = function(name)
            calls = calls + 1
            if name == '/Script/Engine.Default__GameplayStatics' then return statics end
            assert(name == '/Script/Engine.GameplayStatics:GetRealTimeSeconds')
            return function(self, world)
                assert(self == statics and world == context)
                return seconds
            end
        end
        sample = {participants={{component=context}}}
    ''')
    code = (ROOT / edition / "fd_tcode_probe/Scripts/fd_tcode/core/sample_clock.lua").read_text(encoding="utf-8")
    clock = lua.execute(code)
    assert clock.capture(lua.globals().sample) == (123456, "ue_world_real_seconds")
    lua.globals().seconds = .143456
    assert clock.capture(lua.globals().sample)[0] == 143456
    assert lua.globals().calls == 2, "Reflection lookup must not repeat for every sample"
    for value in (-1, float("inf"), float("nan")):
        lua.globals().seconds = value
        assert clock.capture(lua.globals().sample) is None
    lua.execute("StaticFindObject=function() error('unavailable reflection') end")
    unavailable = lua.execute(code)
    assert unavailable.capture(lua.globals().sample) is None
    print(edition, "clock arguments, precision units and fallback passed")
