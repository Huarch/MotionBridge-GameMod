"""Execute the actual reflected scene-binding module with bounded object mocks.

No game, object offsets, player identifiers or device writes are used.
"""
from pathlib import Path
from lupa import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().scripts=(ROOT/'fd_tcode_probe/Scripts').as_posix()
lua.execute("package.path=scripts..'/?.lua;'..package.path")
lua.execute((ROOT/'tools/tests/experiment_binding.lua').read_text(encoding='utf-8'))
