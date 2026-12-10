"""Damage selection/documentation contracts; actual-source checks run in MathTests."""
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


class DamageComponentChecks(unittest.TestCase):
    def test_whole_tail_visibility_is_exclusively_fm_latch_owned(self):
        lua = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        block = lua.split('Damage = verbose_to_dmg_properties(', 1)[1].split('Failures =', 1)[0]
        for cell in ('TAIL', 'TAIL_RIGHT_SIDE', 'TAIL_LEFT_SIDE'):
            entry = re.search(r'\["'+cell+r'"\]\s*=\s*\{critical_damage\s*=\s*(\d+),\s*args\s*=\s*\{([^}]*)\}', block)
            self.assertIsNotNone(entry, cell)
            self.assertEqual(entry[2].strip(), '', cell)
            self.assertEqual(int(entry[1]), 4 if cell == 'TAIL' else 3)
        self.assertNotRegex(block, r'args\s*=\s*\{[^}]*\b159\b')
        self.assertIn('[1055] = "AH-6LTail"', lua)
        self.assertRegex(lua.split('net_animation = {', 1)[1], r'\b159\b')
        writer = (ROOT/'Source/FlightModel/Systems/SeparationDamage.h').read_text()
        self.assertIn('args[159] = tailLost() ? 1.f : 0.f', writer)
        self.assertIn('&& lost_[cell]) args[argument] = 1.f', writer)

    def test_every_declared_zone_has_a_documented_component_entry(self):
        lua = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        block = lua.split('Damage = verbose_to_dmg_properties(', 1)[1].split('Failures =', 1)[0]
        names = set(re.findall(r'\["([^"]+)"\]\s*=', block))
        self.assertEqual(len(names), 41)
        documented = set(re.findall(r'`([A-Za-z_0-9]+)`', (ROOT/'Doc/DamageComponents.md').read_text(encoding='utf-8')))
        self.assertFalse(names - documented, names - documented)

    def test_mission_editor_failure_ids_match_the_dispatcher(self):
        lua = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        block = lua.split('Failures =', 1)[1].split('DamageParts =', 1)[0]
        ids = re.findall(r"id\s*=\s*'([^']+)'", block)
        self.assertEqual(ids, ['engine_core_failure', 'engine_oil_leak', 'main_drive_disconnect'])
        dispatcher = (ROOT/'Source/FlightModel/Systems/Damage.h').read_text()
        for name in ids + ['engfail', 'rotor']:
            self.assertIn('std::strcmp(name, "'+name+'")', dispatcher)

    def test_actual_source_damage_tests_are_selected_and_match_fm_compile_flags(self):
        ns = {'m': 'http://schemas.microsoft.com/developer/msbuild/2003'}
        project = ET.parse(ROOT/'tests/MathTests.vcxproj')
        selected = {item.attrib['Include'] for item in project.findall('.//m:ClCompile[@Include]', ns)}
        generator = (ROOT/'Build/generate_projects.py').read_text()
        runner = (ROOT/'tests/math_tests.cpp').read_text()
        for name, function in (('damage_state_tests.cpp', 'damageStateTests'),
                               ('damage_integration_tests.cpp', 'damageIntegrationTests'),
                               ('impact_state_tests.cpp', 'impactStateTests'),
                               ('ground_contact_observer_tests.cpp', 'groundContactObserverTests')):
            self.assertIn(name, selected)
            self.assertIn('tests/'+name, generator)
            self.assertIn(function+'();', runner)
        actual = (ROOT/'tests/damage_integration_tests.cpp').read_text()
        defines = dict(re.findall(r'^#define\s+(\w+)\s+(\d+)\s*$', actual, re.M))
        fm = ET.parse(ROOT/'Source/FlightModel/AH6L.vcxproj')
        for flag in fm.find('.//m:PreprocessorDefinitions', ns).text.split(';'):
            name, _, value = flag.partition('=')
            if name.startswith(('AH6L_', 'R13_')):
                self.assertEqual(defines.get(name), value, name)

    def test_brake_wear_has_one_damage_owner_and_no_repair_heuristic(self):
        aero = (ROOT/'Source/FlightModel/FlightModel/Aero.cpp').read_text()
        header = (ROOT/'Source/FlightModel/FlightModel/Aero.h').read_text()
        damage = (ROOT/'Source/FlightModel/Systems/Damage.h').read_text()
        self.assertEqual(aero.count('p_Damage->updateRotorBrake('), 1)
        self.assertNotIn('lastBrakeInteg', aero + header)
        self.assertEqual(damage.count('rotorBrake.reset();'), 2)
        self.assertIn('rotorBrake.update(dt, rpm, engaged, collective, isImmortal)', damage)

    def test_rotor_integrity_callbacks_use_damage_state(self):
        source = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        for rotor, method in ((0, 'mainRotorIntegrity'), (1, 'tailRotorIntegrity')):
            block = source.split(f'case ED_FM_PROPELLER_{rotor}_INTEGRITY_FACTOR:', 1)[1].split('case ', 1)[0]
            self.assertIn('damageModel->'+method+'()', block)
            self.assertNotRegex(block, r'return\s+1\s*;')

    def test_component_damage_reaches_active_tail_and_rotor_paths(self):
        empennage = (ROOT/'Source/FlightModel/FlightModel/Profiles/ExperimentalEmpennage.cpp').read_text()
        aero = (ROOT/'Source/FlightModel/FlightModel/Aero.cpp').read_text()
        diagnostics = (ROOT/'Source/FlightModel/FlightModel/BladeLoadingDiagnostics.cpp').read_text()
        direction = (ROOT/'Source/FlightModel/FlightModel/Profiles/ExperimentalAero.cpp').read_text()
        self.assertIn('FULL_FINITE!=0,p_Damage->tailSurfaceIntegrity()', empennage)
        self.assertIn('p_Damage->tailDriveConnected()', empennage)
        self.assertIn('p_Damage->tailRotorBladeIntegrity()', aero)
        self.assertIn('FPB += FP[b][s] * health', aero)
        self.assertIn('bladeSectionIntegrity(b,s)', diagnostics)
        self.assertIn('p_Damage->mainBladeMinimumIntegrity(b)', direction)
        self.assertNotIn('TA += FZA[b] * p_Damage', aero)

    def test_contact_load_policy_is_connected_and_engine_pressure_is_not_transmission(self):
        source = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        self.assertIn('damageModel->updateStructuralImpact(dt,groundMotion,EFMdata->time)', source)
        self.assertIn('damageModel->suspensionFeedback(idx, magnitude,info->struct_compression,info->integrity_factor)', source)
        self.assertNotIn('info->struct_compression > .5', source)
        self.assertIn('EFMdata->impactInput.world(px,py,pz,vx,vy,vz)', source)
        self.assertIn('impactStateTests();', (ROOT/'tests/math_tests.cpp').read_text())
        engine = (ROOT/'Source/FlightModel/Systems/Engine.h').read_text()
        self.assertIn('oilWarning.update(r13RateDt, N1_PCT, oilPressure', engine)
        self.assertNotIn('cautionLight[CL_XmsnPress] =', engine)
        self.assertIn('oilPressureTests();', (ROOT/'tests/math_tests.cpp').read_text())


if __name__ == '__main__':
    unittest.main()
