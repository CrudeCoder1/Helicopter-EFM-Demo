"""Small contributor checks: runtime layout, build configuration and packaging."""
import importlib.util
import json
from pathlib import Path
import re
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'Build'))
import assemble
import build
import package
import prepare_native


class PublicChecks(unittest.TestCase):
    def scratch(self):
        output = build.output_root()/'tests'
        output.mkdir(parents=True, exist_ok=True)
        # Retained small fixtures avoid Windows file-scanner teardown races.
        return Path(tempfile.mkdtemp(prefix='public_', dir=output))

    def test_runtime_manifest_is_complete_and_contains_no_build_artifacts(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertEqual(len(names), 410)
        self.assertEqual(len(set(n.casefold() for n in names)), len(names))
        self.assertIn('LICENSE', names)
        self.assertIn('README.md', names)
        self.assertIn('## Provenance and notices', (ROOT/'README.md').read_text(encoding='utf-8'))
        for name in names:
            self.assertTrue((ROOT/name).is_file(), name)
            self.assertNotIn('..', Path(name).parts)
            self.assertNotIn(Path(name).suffix.lower(), ('.dll', '.lib', '.pdb', '.obj', '.py', '.cpp'))
        self.assertFalse(list(ROOT.rglob('*.dll')))

    def test_quick_start_menu_selects_existing_packaged_missions(self):
        directory = ROOT/'Missions/EN/QuickStart'
        entries = re.findall(r"file\s*=\s*'([^']+\.miz)'", (directory/'quickstart.lua').read_text(encoding='utf-8'))
        self.assertEqual(len(entries), 4)
        packaged = set(json.loads((ROOT/'Build/runtime.json').read_text())['files'])
        for name in entries:
            self.assertTrue((directory/name).is_file(), name)
            self.assertIn('Missions/EN/QuickStart/'+name, packaged)

    def test_visual_studio_projects_are_portable_and_select_current_fm(self):
        ns = {'m': 'http://schemas.microsoft.com/developer/msbuild/2003'}
        projects = list(ROOT.rglob('*.vcxproj'))
        self.assertEqual(len(projects), 7)
        for path in projects:
            tree = ET.parse(path)
            for item in tree.findall('.//m:ClCompile[@Include]', ns)+tree.findall('.//m:ProjectReference', ns):
                self.assertTrue((path.parent/Path(item.attrib['Include'].replace('\\', '/'))).is_file())
        project = (ROOT/'Source/FlightModel/AH6L.vcxproj').read_text()
        for flag in ('R13_DENSITY=1', 'R13_ENGINE_TIME=1', 'R13_FRICTION=1', 'R13_TAIL_POWER=1',
                     'R13_FLAP=0', 'AH6L_SEPARATION_CANDIDATE=1'):
            self.assertIn(flag, project)
        math = (ROOT/'Source/FlightModel/FlightModel/Profiles/FullPackageMath.h').read_text()
        for flag in ('FULL_FINITE 1', 'FULL_ENDPLATES 1', 'FULL_MR 1', 'FULL_TR_FIN 1', 'FULL_STRIPS 6'):
            self.assertIn('#define '+flag, math)

    def test_authored_text_has_no_personal_home_paths(self):
        private = re.compile(r'(?i)[a-z]:[\\/]users[\\/](?!<|%)[^\\/\s"\']+|/home/[a-z0-9_][^/\s"\']*')
        for path in ROOT.rglob('*'):
            if path.is_file() and path.suffix.lower() in ('.py', '.cpp', '.h', '.lua', '.json', '.md', '.props', '.vcxproj', '.yml'):
                self.assertIsNone(private.search(path.read_text(encoding='utf-8-sig')), str(path.relative_to(ROOT)))

    def test_exact_host_gate_rejects_unsupported_build_before_output(self):
        output = self.scratch()/'no_output'
        class UnsupportedImage:
            def __init__(self, path):
                self.data = b'unsupported host fixture'
        with patch.object(prepare_native, 'PE', UnsupportedImage):
            with self.assertRaisesRegex(ValueError, 'Unsupported DCS binary'):
                prepare_native.prepare(Path('unused'), output, Path('unused'))
        self.assertFalse(output.exists())

    def test_assembly_and_zip_round_trip_preserve_exact_selected_bytes(self):
        scratch = self.scratch()
        source = scratch/'source'
        (source/'Build').mkdir(parents=True)
        (source/'entry.lua').write_bytes(b'-- fixture\n')
        (source/'LICENSE').write_bytes(b'licence fixture\n')
        (source/'Build/runtime.json').write_text(json.dumps({'files': ['entry.lua', 'LICENSE']}))
        binaries = scratch/'binaries'
        binaries.mkdir()
        for name in assemble.BINARIES:
            (binaries/name).write_bytes(b'MZ synthetic fixture '+name.encode())
        with patch.object(assemble, 'ROOT', source):
            receipt = assemble.assemble(binaries, scratch/'stage')
        output = scratch/'release.zip'
        package.package(scratch/'stage/latest.json', output)
        self.assertEqual(output.with_name(output.name+'.sha256').read_bytes(),
                         (assemble.sha(output)+'  '+output.name+'\n').encode('ascii'))
        with zipfile.ZipFile(output) as archive:
            self.assertEqual(set(archive.namelist()), {'AH-6L/'+n for n in receipt['sha256']})
        with self.assertRaises(ValueError):
            package.package(scratch/'stage/latest.json', output)
        (Path(receipt['directory'])/'entry.lua').write_text('changed')
        with self.assertRaisesRegex(ValueError, 'module changed'):
            package.package(scratch/'stage/latest.json', scratch/'changed.zip')

    def test_source_and_profile_outputs_are_refused(self):
        for target in (ROOT/'output', ROOT.parent/'Saved Games/DCS/Mods/aircraft/AH-6L',
                       ROOT.parent/'DCSWorld/bin'):
            with self.assertRaises(ValueError):
                assemble.safe_output(target)

    def test_windows_reparse_guard_does_not_require_python_312(self):
        path = self.scratch()/'linked'
        with patch.object(Path, 'lstat', return_value=SimpleNamespace(st_mode=0, st_file_attributes=0x400)):
            self.assertTrue(assemble.linked(path))
            with self.assertRaisesRegex(ValueError, 'Linked output'):
                assemble.safe_output(path)

    def test_generated_output_is_under_configured_external_workdir(self):
        config = json.loads((ROOT/'development-workdir.json').read_text(encoding='utf-8'))
        expected = (ROOT/config['directory']/'build').resolve()
        self.assertEqual(build.output_root(), expected)
        self.assertFalse(expected.is_relative_to(ROOT))
        props = (ROOT/'Build/Project.props').read_text(encoding='utf-8')
        self.assertIn('development-workdir.json', props)
        self.assertIn("'$(DevelopmentWorkdir)', 'build', 'native'", props)


if __name__ == '__main__':
    unittest.main()
