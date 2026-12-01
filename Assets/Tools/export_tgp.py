"""Export the final prepared near/far turret scenes with the official exporter."""
import argparse
import hashlib
import json
from pathlib import Path
import sys

import bpy
sys.path.insert(0, str(Path(__file__).resolve().parent))
from edm_exporter import load_exporter


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', required=True, type=Path)
    parser.add_argument('--exporter', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:])
    output = args.output.resolve()
    if output.exists():
        raise ValueError('Choose a new export directory')
    before = hashlib.sha256(args.source.read_bytes()).hexdigest()
    load_exporter(args.exporter.resolve())
    bpy.ops.wm.open_mainfile(filepath=str(args.source.resolve()), load_ui=False)
    from collection_walker import _write
    from materials.material_tools import check_materials_validity
    from logger import log
    (output/'Shapes').mkdir(parents=True)
    (output/'Textures').mkdir()
    for image in bpy.data.images:
        if image.packed_file:
            target = output/'Textures'/(image.name+'.tga')
            target.write_bytes(bytes(image.packed_file.data))
            image.filepath_raw = str(target)
    shapes = {}
    for scene, name in (('AH6LMX15D_near', 'AH6LMX15D_Chin'), ('AH6LMX15D_far', 'AH6LMX15D_Chin_far')):
        bpy.context.window.scene = bpy.data.scenes[scene]
        bpy.context.scene.frame_set(100)
        bpy.context.view_layer.update()
        check_materials_validity()
        target = output/'Shapes'/(name+'.edm')
        _write(bpy.context, str(target))
        if log.errors:
            raise ValueError(str(log.errors))
        shapes[target.name] = hashlib.sha256(target.read_bytes()).hexdigest()
    if hashlib.sha256(args.source.read_bytes()).hexdigest() != before:
        raise ValueError('Input source changed during export')
    (output/'export_manifest.json').write_text(json.dumps({'source_sha256': before, 'shapes': shapes}, indent=2))
    print('PASS: turret near/far EDM export; source unchanged')


if __name__ == '__main__':
    main()
