"""Selected beta metadata/assets only; never native collision/flight acceptance."""
import hashlib
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ReleaseCandidateChecks(unittest.TestCase):
    def test_version_and_release_notes_agree(self):
        self.assertIn('version         = "0.2.0-ah6l"', (ROOT/'entry.lua').read_text())
        notes = (ROOT/'Doc/ReleaseNotes-v0.2.0.md').read_text()
        self.assertIn('v0.2.0 beta', notes)
        self.assertIn('Both-skid loss', notes)
        self.assertIn('Beta software', notes)

    def test_selected_collision_is_full_anatomical_candidate_not_removal_probe(self):
        manifest = json.loads((ROOT/'Shapes/AH-6L_Collision.provenance.json').read_text())
        path = ROOT/manifest['asset']
        self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), manifest['sha256'])
        self.assertEqual(manifest['sha256'], '5b4225c5721795a940aa4c331d60aba7c7733d09b09549acc191212d60f614f1')
        self.assertTrue(manifest['contact_line_records_unchanged'])
        self.assertTrue(manifest['other_collision_records_graph_and_draw_gates_unchanged'])


if __name__ == '__main__':
    unittest.main()
