"""Scratchpad workflows and real cockpit Lua under mocked DCS boundaries.

Offline checks do not establish native input delivery or rendered/VR legibility.
"""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class MFKChecks(unittest.TestCase):
    def run_lua(self, name):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for n in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(n))), None)
        if lua:
            subprocess.run([lua, 'tests/'+name], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests'/name).read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa to execute MFK checks')

    def test_runtime_manifest_and_single_availability_owners(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn('Cockpit/Scripts/Modern/scratchpad.lua', names)
        nav = (ROOT/'Cockpit/Scripts/Modern/nav_device.lua').read_text()
        self.assertNotIn("set('AH6LMFK_AVAILABLE'", nav)
        self.assertIn("set('AH6LMFK_SCRATCH_AVAILABLE'", nav)

    def test_scratchpad_field_and_filter_workflows(self):
        self.run_lua('mfk_workflow_tests.lua')

    def test_engine_oil_pressure_alert_and_actual_pressure_readout(self):
        self.run_lua('oil_pressure_tests.lua')

    def test_fuel_pump_selector_binding_and_mfd_routing(self):
        self.run_lua('fuel_system_tests.lua')

    def test_actual_keypad_nav_and_clipboard_devices(self):
        self.run_lua('mfk_device_tests.lua')

    def test_both_heads_all_page_drawing_contracts(self):
        self.run_lua('mfk_drawing_tests.lua')


if __name__ == '__main__':
    unittest.main()
