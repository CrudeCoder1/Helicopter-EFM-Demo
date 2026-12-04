"""Recorder contract checks; optional Lua 5.1/LuaJIT or lupa runtime execution."""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = 'Cockpit/Scripts/Systems/EngineStatusRecorder.lua'


class EngineStatusChecks(unittest.TestCase):
    def test_status_module_is_packaged_and_both_recorders_use_it(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn(MODULE, names)
        for name in ('Avionics.lua', 'YawRecorder.lua'):
            text = (ROOT/'Cockpit/Scripts/Systems'/name).read_text()
            self.assertIn('Systems/EngineStatusRecorder.lua', text)
            self.assertIn('EngineStatusRecorder.headers', text)
            self.assertIn('engineStatus:read(', text)

    def test_sampled_parameters_have_existing_fm_publishers(self):
        text = (ROOT/MODULE).read_text()
        parameters = re.findall(r'\{"[a-z0-9_]+", "([A-Z0-9_]+)"\}', text)
        self.assertEqual(len(parameters), 27)
        publishers = '\n'.join(p.read_text(encoding='utf-8')
                               for p in (ROOT/'Source/FlightModel').rglob('*')
                               if p.is_file() and p.suffix in ('.cpp', '.h'))
        for parameter in parameters:
            self.assertIn('"'+parameter+'"', publishers, parameter)
        self.assertNotIn(':set(', text)
        self.assertNotIn('dispatch', text.lower())

    def test_lua_sampler_and_actual_csv_writers(self):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for name in ('lua5.1', 'luajit', 'lua')
                        if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/engine_status_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/engine_status_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa to execute recorder tests')


if __name__ == '__main__':
    unittest.main()
