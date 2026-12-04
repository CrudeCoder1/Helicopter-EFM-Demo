"""Weapon startup contract and optional execution of the actual Lua controller."""
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class WeaponStartupChecks(unittest.TestCase):
    def test_hot_start_configuration_and_documentation(self):
        source = (ROOT/'Cockpit/Scripts/Systems/Weapons.lua').read_text()
        self.assertIn('birth == "GROUND_HOT" or birth == "AIR_HOT"', source)
        self.assertIn('initializeSwitch(device_commands.MasterArm,0)', source)
        for switch in ('AMSPwrSw', 'LftGunPwr', 'RhtGunPwr', 'LftGunArm', 'RhtGunArm',
                       'LftGunMode', 'RhtGunMode'):
            self.assertIn('initializeSwitch(device_commands.'+switch+',ready)', source)
        readme = (ROOT/'README.md').read_text(encoding='utf-8')
        self.assertIn('Master arm starts **SAFE** on every start', readme)
        self.assertIn('PWR / ARM / NORM', readme)
        self.assertNotIn('default safe/off even on hot starts', readme)

    def test_lua_hot_cold_and_airborne_master_safe_gates(self):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for name in ('lua5.1', 'luajit', 'lua')
                        if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/weapon_startup_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/weapon_startup_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa to execute weapon startup tests')


if __name__ == '__main__':
    unittest.main()
