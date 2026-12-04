"""Governor wiring checks; dynamics execute in the MathTests C++ target."""
import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class GovernorChecks(unittest.TestCase):
    def test_appended_native_ids_match_lua_registry(self):
        header = (ROOT/'Source/FlightModel/Systems/GovernorTrim.h').read_text()
        lua = (ROOT/'Cockpit/Scripts/command_defs.lua').read_text()
        commands = re.findall(r'^\s*(\w+)\s*=\s*counter\(\)', lua.split('count = 3020', 1)[1], re.M)
        self.assertEqual(commands[-3:], ['ARC210_squelch', 'P_N2GovTrim', 'CP_N2GovTrim'])
        for cpp, name in [('PilotCommand', 'P_N2GovTrim'), ('CopilotCommand', 'CP_N2GovTrim')]:
            value = int(re.search(r'constexpr int '+cpp+r' = (\d+);', header)[1])
            self.assertEqual(value, 3021+commands.index(name))
        fm = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        dispatch = fm.split('void ed_fm_set_command', 1)[1]
        self.assertLess(dispatch.index('governorCommand(command, value)'), dispatch.index('modf(value'))

    def test_actual_lua_clickables_bindings_and_helper(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/governor_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/governor_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for governor wiring tests')


if __name__ == '__main__':
    unittest.main()
