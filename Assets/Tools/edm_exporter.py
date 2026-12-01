"""Load the supported official exporter in this Blender process only."""
from pathlib import Path
import importlib.util
import subprocess
import sys

PIN = '8562a71d07707a3194ddee4ad1fcf8e4a44ab50b'


def load_exporter(root):
    root = Path(root)
    if subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip() != PIN:
        raise ValueError('Use the pinned official EDM exporter revision')
    if subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=root, text=True).strip():
        raise ValueError('Exporter checkout has tracked modifications')
    sys.path[:0] = [str(root), str(root/'io_scene_edm')]
    spec = importlib.util.spec_from_file_location('materials', root/'io_scene_edm/Materials/__init__.py',
                 submodule_search_locations=[str(root/'io_scene_edm/Materials')])
    module = importlib.util.module_from_spec(spec)
    sys.modules['materials'] = module
    spec.loader.exec_module(module)
    import io_scene_edm
    from utils import EDMPath
    EDMPath.full_plugin_path = str(root/'io_scene_edm')
    io_scene_edm.register()
    return io_scene_edm
