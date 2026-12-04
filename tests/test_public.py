"""Small contributor checks: runtime layout, build configuration and packaging."""
import importlib.util
import hashlib
import json
from pathlib import Path
import re
import struct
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
import native_bundle
from bundle_fixture import make_bundle


class PublicChecks(unittest.TestCase):
    def scratch(self):
        output = build.output_root()/'tests'
        output.mkdir(parents=True, exist_ok=True)
        # Retained small fixtures avoid Windows file-scanner teardown races.
        return Path(tempfile.mkdtemp(prefix='public_', dir=output))

    def test_runtime_manifest_is_complete_and_contains_no_build_artifacts(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertEqual(len(names), 412)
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
        self.assertEqual(len(projects), 3)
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

    def test_multiplayer_includes_signed_rotor_visual_arguments(self):
        aircraft = (ROOT/'AH-6L.lua').read_text(encoding='utf-8')
        block = re.search(r'net_animation\s*=\s*\{(.*?)\}', aircraft, re.S).group(1)
        block = re.sub(r'--[^\n]*', '', block)
        arguments = [int(n) for n in re.findall(r'\b\d+\b', block)]
        self.assertEqual(len(arguments), len(set(arguments)))
        for argument in (36, 280, 281, 282, 283, 284, 285, 286):
            self.assertIn(argument, arguments)

    def test_first_kneeboard_keeps_start_order_and_original_runtime_path(self):
        page = (ROOT/'Cockpit/Scripts/KNEEBOARD/pages/1.lua').read_text()
        self.assertIn('AH6L_kneeboardPage1.dds', page)
        svg = ET.parse(ROOT/'Assets/Source/Kneeboard/Checklist.svg').getroot()
        self.assertEqual((svg.attrib['width'], svg.attrib['height']), ('900', '1352'))
        text = ' '.join(svg.itertext())
        for instruction in ('CUTOFF', 'PRESS AND HOLD', 'WAIT FOR 12%', 'THEN TO IDLE',
                            'RELEASE AT 58-60% N1', 'BEFORE CRANKING.', 'Cutoff does not reset engine damage.'):
            self.assertIn(instruction, text)

    def test_first_kneeboard_dds_has_complete_lossless_mip_chain(self):
        data = (ROOT/'Cockpit/Textures/Avionics/AH6L_kneeboardPage1.dds').read_bytes()
        self.assertEqual(data[:4], b'DDS ')
        self.assertEqual(struct.unpack_from('<I', data, 4)[0], 124)
        height, width = struct.unpack_from('<II', data, 12)
        self.assertEqual((width, height), (900, 1352))
        self.assertEqual(data[84:88], b'\0'*4)  # Uncompressed, 32 bits per pixel.
        self.assertEqual(struct.unpack_from('<I', data, 88)[0], 32)
        sizes = []
        while True:
            sizes.append(width*height*4)
            if (width, height) == (1, 1):
                break
            width, height = max(1, width//2), max(1, height//2)
        self.assertEqual(struct.unpack_from('<I', data, 28)[0], len(sizes))
        self.assertEqual(len(data), 128+sum(sizes))

    def test_authored_text_has_no_personal_home_paths(self):
        private = re.compile(r'(?i)[a-z]:[\\/]users[\\/](?!<|%)[^\\/\s"\']+|/home/[a-z0-9_][^/\s"\']*')
        for path in ROOT.rglob('*'):
            if path.is_file() and path.suffix.lower() in ('.py', '.cpp', '.h', '.lua', '.json', '.md', '.props', '.vcxproj', '.yml'):
                self.assertIsNone(private.search(path.read_text(encoding='utf-8-sig')), str(path.relative_to(ROOT)))

    def test_aircraft_build_has_no_native_source_or_simulator_dependency(self):
        generator = (ROOT/'Build/generate_projects.py').read_text()
        for name in ('NativeSDK', 'prepare_native.py', 'Source/TGP', 'DCSRoot'):
            self.assertNotIn(name, generator)
        self.assertFalse((ROOT/'ThirdParty/DCS-Avionics').exists())
        self.assertFalse((ROOT/'Build/prepare_native.py').exists())

    def test_aircraft_docs_keep_producer_implementation_in_component_source(self):
        documents = [ROOT/'README.md', ROOT/'AGENTS.md', *(ROOT/'Doc').glob('*.md')]
        producer_details = ('globalWorldManager', 'NativeProfilesBuild.h',
                            'Build/prepare_native.py', 'Build/check_compatibility.py',
                            'Build/native_profiles.json', 'Source/Compatibility/WindowsIdentity.h')
        for path in documents:
            text = path.read_text(encoding='utf-8')
            for detail in producer_details:
                self.assertNotIn(detail, text, str(path.relative_to(ROOT)))
        readme = (ROOT/'README.md').read_text(encoding='utf-8')
        for notice in ('DCS-Avionics', 'paweljarosz82', 'GPL', 'corresponding-source'):
            self.assertIn(notice, readme)

    def test_delivery_docs_and_relative_markdown_links_are_current(self):
        documents = [*ROOT.glob('*.md'), *(ROOT/'Doc').glob('*.md'), ROOT/'Assets/README.md']
        for path in documents:
            text = path.read_text(encoding='utf-8')
            self.assertNotIn('NativeAvionics.md', text, str(path))
            self.assertNotIn('-native-source.zip', text, str(path))
            self.assertNotIn('-native-bundle.json', text, str(path))
            for link in re.findall(r'\]\(([^\s)]+)\)', text):
                if '://' in link or link.startswith(('#', 'mailto:')):
                    continue
                self.assertTrue((path.parent/link.split('#')[0]).exists(), (path, link))
        releases = (ROOT/'Doc/GitHubReleases.md').read_text(encoding='utf-8')
        self.assertIn('one delivery zip', releases.lower())
        self.assertIn('Source/NativeAvionics/', releases)
        self.assertNotIn('$source =', releases)
        self.assertIn('gh release create', releases)
        self.assertIn('--verify-tag --draft', releases)
        self.assertIn('gh release upload', releases)
        self.assertFalse((ROOT/'Doc/GitLabReleases.md').exists())
        for path in documents:
            text = path.read_text(encoding='utf-8')
            for stale in ('GitLabReleases.md', 'Deploy > Releases', 'glab ', 'Generic Package Registry'):
                self.assertNotIn(stale, text, str(path))

    def test_release_readme_has_one_current_model_overview(self):
        readme = (ROOT/'README.md').read_text(encoding='utf-8')
        self.assertEqual(readme.count('## Features and specifications\n'), 1)
        self.assertNotRegex(readme, r'\bR1[3-6]\b|#version-log|## Version log')
        for feature in ('Physical air-density scaling', 'Time-based engine response',
                        'Continuous drivetrain losses', 'Working collective N2 governor trim',
                        'Operating-limit and exceedance tracking', '24-panel',
                        '96–103%', 'one percentage point per second',
                        'blade-torsion/control-compliance research is not part',
                        'The damage model, sounds and modern MFD features are very early WIP',
                        '## Provenance and notices'):
            self.assertIn(feature, readme)

    def test_native_loaders_use_prefix_free_dlls_and_matching_lua_exports(self):
        entry = (ROOT/'entry.lua').read_text()
        binaries = re.search(r'binaries\s*=\s*\{(.*?)\}', entry, re.S).group(1)
        self.assertEqual(re.findall(r"'([^']+)'", binaries), ['AH6L', 'TGP'])
        for relative, module in (
                ('Cockpit/Scripts/Radios/Stock/panel.lua', 'RadioOps'),
                ('Cockpit/Scripts/Radios/Stock/radio.lua', 'RadioOps'),
                ('Cockpit/Scripts/ARGUS7000/device/ARGUS7000_Device.lua', 'StockADF')):
            text = (ROOT/relative).read_text()
            self.assertIn('/bin/'+module+".dll','luaopen_"+module+"'", text)
            self.assertNotIn('luaopen_AH6L', text)
        self.assertEqual(set(assemble.BINARIES), {'AH6L.dll', 'TGP.dll', 'RadioOps.dll', 'StockADF.dll'})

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
        manifest, pin = make_bundle(scratch/'bundle')
        with patch.object(assemble, 'ROOT', source):
            receipt = assemble.assemble(binaries, scratch/'stage', manifest, pin)
        output = scratch/'release.zip'
        package.package(scratch/'stage/latest.json', output)
        self.assertEqual(output.with_name(output.name+'.sha256').read_bytes(),
                         (assemble.sha(output)+'  '+output.name+'\n').encode('ascii'))
        with zipfile.ZipFile(output) as archive:
            source_names = {package.SOURCE_PREFIX+n for n in native_bundle.REQUIRED_SOURCE | {'source-manifest.json'}}
            self.assertEqual(set(archive.namelist()), {'AH-6L/'+n for n in receipt['sha256']} | source_names |
                             {package.INSTALL_NOTE, package.NATIVE_MANIFEST, package.DELIVERY_MANIFEST})
            self.assertEqual(archive.read('AH-6L/bin/TGP.dll'),
                             (manifest.parent/'bin/TGP.dll').read_bytes())
            self.assertEqual(archive.read(package.NATIVE_MANIFEST), manifest.read_bytes())
            with zipfile.ZipFile(manifest.parent/native_bundle.SOURCE) as source_archive:
                for name in source_archive.namelist():
                    self.assertEqual(archive.read(package.SOURCE_PREFIX+name), source_archive.read(name))
            delivery = json.loads(archive.read(package.DELIVERY_MANIFEST))
            self.assertEqual(delivery['native_bundle_sha256'], pin)
            self.assertEqual(set(delivery['sha256']), set(archive.namelist())-{package.DELIVERY_MANIFEST})
            for name, digest in delivery['sha256'].items():
                self.assertEqual(hashlib.sha256(archive.read(name)).hexdigest(), digest)
            self.assertFalse(any(n.lower().endswith('.zip') for n in archive.namelist()))
        self.assertEqual({p.name for p in scratch.glob('release*')}, {'release.zip', 'release.zip.sha256'})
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
