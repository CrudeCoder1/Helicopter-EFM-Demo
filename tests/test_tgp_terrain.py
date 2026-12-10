"""Aircraft-side Lua terrain contract checks; no native/FPS acceptance."""
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import unittest
ROOT=Path(__file__).resolve().parents[1]

class TGPTerrainChecks(unittest.TestCase):
    def test_lua_terrain_accuracy_and_per_tick_cache(self):
        lua=os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua=next((p for name in ('lua5.1','luajit','lua')if(p:=shutil.which(name))),None)
        if lua:
            subprocess.run([lua,'tests/tgp_terrain_tests.lua'],cwd=ROOT,check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime=LuaRuntime();runtime.globals().AH6L_TEST_ROOT=ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/tgp_terrain_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa')

    def test_device_requests_explicit_diagnostics_and_tick_scoped_cache(self):
        text=(ROOT/'Cockpit/Scripts/TGP/device.lua').read_text()
        self.assertIn('AH6LTGP_DIAGNOSTICS=false',text)
        self.assertIn("AH6LTGP_LOG_DIR=lfs.writedir()..'Logs/'",text)
        self.assertIn('range.new_tick_cache()',text)
        self.assertIn('return cast_range(stamp,terrain.GetHeight,x,y,z,dx,dy,dz,20000)',text)

if __name__=='__main__':
    unittest.main()
