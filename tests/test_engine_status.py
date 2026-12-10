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
        self.assertEqual(len(parameters), 77)
        publishers = '\n'.join(p.read_text(encoding='utf-8')
                               for p in (ROOT/'Source/FlightModel').rglob('*')
                               if p.is_file() and p.suffix in ('.cpp', '.h'))
        for parameter in parameters:
            self.assertIn('"'+parameter+'"', publishers, parameter)
        self.assertNotIn(':set(', text)
        self.assertNotIn('dispatch', text.lower())

    def test_ground_observer_generated_fields_match_cpp_schema(self):
        lua = (ROOT/MODULE).read_text()
        cpp = (ROOT/'Source/FlightModel/Diagnostics/GroundContactObservation.h').read_text()
        def values(text, pattern):
            return re.findall(r'"([a-zA-Z0-9_]+)"', re.search(pattern, text, re.S).group(1))
        globals_lua = values(lua, r'local groundGlobals = \{(.*?)\n\}')
        contacts_lua = values(lua, r'local groundContact = \{(.*?)\n\}')
        self.assertEqual(len(globals_lua), 49)
        self.assertEqual(len(contacts_lua), 40)
        self.assertEqual([s.upper() for s in globals_lua], values(cpp, r'GlobalNames\[\]=\{(.*?)\n\}'))
        self.assertEqual([s.upper() for s in contacts_lua], values(cpp, r'ContactNames\[\]=\{(.*?)\n\}'))
        source = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        self.assertIn('std::string("AH6L_GC_")+GlobalNames[i]', source)
        self.assertIn('std::string("AH6L_GC_C")+std::to_string(c)+"_"+ContactNames[i]', source)
        self.assertNotIn('Systems/Damage.h', cpp)
        self.assertNotIn('StructuralImpactDamage', cpp)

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

    def test_callback_generated_fields_match_declared_zones_and_cpp(self):
        lua = (ROOT/MODULE).read_text()
        cpp = (ROOT/'Source/FlightModel/Diagnostics/DamageCallbacks.h').read_text()
        globals_lua = re.findall(r'"([a-z_]+)"', re.search(r'local callbackGlobals = \{(.*?)\n\}', lua, re.S).group(1))
        globals_cpp = re.findall(r'"([A-Z_]+)"', re.search(r'GlobalNames\[\]=\{(.*?)\n\}', cpp, re.S).group(1))
        self.assertEqual(len(globals_lua), 19)
        self.assertEqual([s.upper() for s in globals_lua], globals_cpp)
        cells_lua = re.findall(r'\d+', re.search(r'local callbackCells = \{(.*?)\}', lua, re.S).group(1))
        cells_cpp = re.findall(r'\d+', re.search(r'int Cells\[\]=\{(.*?)\}', cpp, re.S).group(1))
        self.assertEqual(cells_lua, cells_cpp)
        self.assertEqual(len(set(cells_cpp)), 41)
        names = re.findall(r'"([A-Za-z_0-9]+)"', re.search(r'CellNames\[\]=\{(.*?)\}', cpp, re.S).group(1))
        aircraft = (ROOT/'AH-6L.lua').read_text()
        zones = re.findall(r'\["([A-Za-z_0-9]+)"\]\s*=', aircraft.split('Damage = verbose_to_dmg_properties(',1)[1].split('Failures =',1)[0])
        self.assertEqual(set(names), set(zones))
        mapping = dict(zip(names, map(int, cells_cpp)))
        self.assertEqual({n:mapping[n] for n in ('KEEL_CENTER','BLADE_6_IN','BLADE_6_OUT','Line_STABIL_L','Line_STABIL_R')},
                         {'KEEL_CENTER':41,'BLADE_6_IN':79,'BLADE_6_OUT':81,'Line_STABIL_L':47,'Line_STABIL_R':48})
        source = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        self.assertIn('std::string("AH6L_DCB_")+GlobalNames[i]', source)
        self.assertIn('std::string("AH6L_DCB_C")+std::to_string(Cells[c])+"_"+suffixes[i]', source)

    def test_fuel_transaction_fields_match_actual_fuel_publisher(self):
        lua = (ROOT/MODULE).read_text()
        cpp = (ROOT/'Source/FlightModel/Systems/FuelSystem.h').read_text()
        fields = re.findall(r'"([a-z_]+)"', re.search(r'local fuelFields = \{(.*?)\n\}', lua, re.S)[1])
        names = re.findall(r'"([A-Z_]+)"', re.search(r'fuelNames\[\] = \{(.*?)\n\s*\}', cpp, re.S)[1])
        self.assertEqual(len(fields), 15)
        self.assertEqual([n.upper() for n in fields], names)
        self.assertIn('std::string("AH6L_FUEL_")+fuelNames[i]', cpp)
        self.assertIn('publishFuelObservation(dt,true)', cpp)


if __name__ == '__main__':
    unittest.main()
