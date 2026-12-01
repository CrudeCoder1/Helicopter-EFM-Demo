"""Display export/control geometry shared with the final authoring model."""
import hashlib
import json
from pathlib import Path

PATH = Path(__file__).resolve().parents[1]/'Source/MFDL/layout.json'


def load():
    spec = json.loads(PATH.read_text())
    if len(spec['controls']) != 21:
        raise ValueError('Review the complete display/control contract')
    return spec


def digest():
    return hashlib.sha256(PATH.read_bytes()).hexdigest()
