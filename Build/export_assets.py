"""Export final authoring models to a fresh external directory; never install."""
import argparse
import os
from pathlib import Path
import subprocess
import uuid

from build import ROOT, output_root


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--blender', required=True, type=Path)
    parser.add_argument('--exporter', required=True, type=Path)
    args = parser.parse_args()
    output = output_root()/'assets'/uuid.uuid4().hex
    jobs = [('export_mfdl.py', 'MFDL/Display.blend', 'pilot', ['--head', 'PILOT']),
            ('export_mfdl.py', 'MFDL/Display.blend', 'copilot', ['--head', 'COPILOT']),
            ('export_mfk.py', 'MFK/Keyboard.blend', 'keyboard', []),
            ('export_tgp.py', 'TGP/Turret.blend', 'turret', [])]
    for script, source, name, extra in jobs:
        subprocess.run([str(args.blender.resolve()), '--background', '--factory-startup',
            '--python-exit-code', '1', '--python', str(ROOT/'Assets/Tools'/script), '--',
            '--source', str(ROOT/'Assets/Source'/source), '--exporter', str(args.exporter.resolve()),
            '--output', str(output/name), *extra], check=True,
            env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))
    print('Exported assets: '+str(output))


if __name__ == '__main__':
    main()
