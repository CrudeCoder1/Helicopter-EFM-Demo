"""Default-page coverage, dark-theme contrast, rendering and pilot workflows."""
import importlib.util
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SPEC = ROOT/'Assets/Source/Kneeboard/pages.json'


def renderer():
    spec = importlib.util.spec_from_file_location('kneeboard_renderer', ROOT/'Assets/Tools/render_kneeboard.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class KneeboardChecks(unittest.TestCase):
    def test_all_eight_default_pages_have_matching_editable_sources_and_runtime(self):
        spec = renderer().catalogue()
        runtime = set(json.loads((ROOT/'Build/runtime.json').read_text())['files'])
        self.assertEqual(len(spec['pages']), 8)
        for page in spec['pages']:
            loader = (ROOT/f"Cockpit/Scripts/KNEEBOARD/pages/{page['number']}.lua").read_text()
            self.assertIn(page['output'], loader)
            self.assertIn('Cockpit/Textures/Avionics/'+page['output'], runtime)
            for source in page.get('sources', []):
                self.assertTrue((ROOT/source).is_file(), source)
            if 'source' in page:
                self.assertTrue((SPEC.parent/page['source']).is_file())
        self.assertNotIn('AH-6J', SPEC.read_text())

    def test_theme_has_high_contrast_on_all_backgrounds(self):
        module = renderer()
        theme = module.catalogue()['theme']
        for text in ('text', 'muted', 'accent', 'warning'):
            for background in ('background', 'surface', 'header'):
                self.assertGreaterEqual(module.contrast_ratio(theme[text], theme[background]), 7)
        svg = ET.parse(SPEC.parent/'Checklist.svg').getroot()
        self.assertEqual(svg.attrib['fill'], theme['text'])
        self.assertEqual(svg[0].attrib['fill'], theme['background'])
        for item in svg:
            if item.tag.endswith('rect'):
                self.assertIn(item.attrib['fill'], (theme['background'], theme['surface'], theme['header']))

    def test_instructions_distinguish_adf_overlay_and_active_route_changes(self):
        spec = json.loads(SPEC.read_text())
        text = json.dumps(spec)
        for phrase in ('ARC-182 DF OR ARC-210 ADF', 'radio pointer (TACAN or ADF)',
                       'Trimble browsing alone does NOT pause AUTO', 'not real 3100',
                       '64 points per plan', 'No signal-based source switching'):
            self.assertIn(phrase, text)
        self.assertNotIn('Browsing never changes guidance', text)

    def test_selected_runtime_pixels_match_all_eight_rendered_sources(self):
        if not importlib.util.find_spec('PIL'):
            self.skipTest('Optional Pillow needed for pixel-level kneeboard rendering checks')
        from PIL import Image
        module = renderer()
        regular = Path(os.environ.get('AH6L_TEST_FONT', str(Path(os.environ.get('WINDIR', 'C:/Windows'))/'Fonts/arial.ttf')))
        bold = Path(os.environ.get('AH6L_TEST_BOLD_FONT', str(Path(os.environ.get('WINDIR', 'C:/Windows'))/'Fonts/arialbd.ttf')))
        if not regular.is_file() or not bold.is_file():
            self.skipTest('Supply Arial paths via AH6L_TEST_FONT / AH6L_TEST_BOLD_FONT')
        spec = module.catalogue()
        supplied = {'regular': hashlib.sha256(regular.read_bytes()).hexdigest(),
                    'bold': hashlib.sha256(bold.read_bytes()).hexdigest()}
        if supplied != spec['reference_font_sha256']:
            self.skipTest('Reference Arial font identities differ; pixel equivalence requires matching authoring inputs')
        for page in spec['pages']:
            expected = module.render(SPEC.parent/page['source'], regular, bold) if 'source' in page else module.render_navigation(page, spec['theme'], regular, bold)
            with Image.open(ROOT/'Cockpit/Textures/Avionics'/page['output']) as actual:
                self.assertEqual(actual.size, expected.size, page['output'])
                self.assertEqual(actual.convert('RGBA').tobytes(), expected.tobytes(), page['output'])

    def test_lua_argus_trimble_documented_workflows(self):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/navigation_kneeboard_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/navigation_kneeboard_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for navigation workflow checks')


if __name__ == '__main__':
    unittest.main()
