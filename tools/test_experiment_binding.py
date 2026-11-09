"""Execute the Demo instance binder, detector and sampler with object mocks.

This does not verify Unreal reflection, VR or physical-device behavior.
"""
from pathlib import Path
from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().scripts = (ROOT / "fd_tcode_probe/Scripts").as_posix()
lua.execute("package.path=scripts..'/?.lua;'..package.path")
lua.execute((ROOT / "tools/tests/experiment_binding.lua").read_text(encoding="utf-8"))
