"""Export a separate MFK copy with the pinned official ED exporter. No install."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys

import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from edm_exporter import load_exporter, PIN as EXPORTER_PIN


def press_travel(key, world_travel=.0008):
    """Convert physical press travel into this key's parent-space location Y.

    Do not apply/reset the user's transforms. matrix_parent_inverse participates
    in Blender parenting, so parent.scale.y alone is not the effective scale.
    """
    axis=Vector((0,1,0))
    if key.parent is not None:
        axis=(key.parent.matrix_world@key.matrix_parent_inverse).to_3x3()@axis
    scale=axis.length
    assert math.isfinite(scale)and scale>1e-9, 'Degenerate/nonfinite key press axis: '+key.name
    assert math.isfinite(world_travel)and world_travel>0, 'Invalid physical key travel'
    return world_travel/scale,scale


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source',type=Path,required=True)
    p.add_argument('--exporter',type=Path,required=True)
    p.add_argument('--output',type=Path,required=True)
    a=p.parse_args(sys.argv[sys.argv.index('--')+1:])
    a.source=a.source.resolve();a.exporter=a.exporter.resolve();a.output=a.output.resolve()
    assert not a.output.exists(),'Choose a new output directory'
    assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=a.exporter,text=True).strip()==EXPORTER_PIN
    assert not subprocess.check_output(['git','status','--porcelain','--untracked-files=no'],cwd=a.exporter,text=True).strip()
    provenance='clean pinned Git checkout'
    original=hashlib.sha256(a.source.read_bytes()).hexdigest()
    keys=json.loads(a.source.with_name('keys.json').read_text())
    bpy.ops.wm.open_mainfile(filepath=str(a.source))
    exporter=load_exporter(a.exporter)
    from materials.materials import build_material_descriptions
    from materials.material_default import DefaultMaterial
    from objects_custom_props import get_edm_props
    from enums import NodeSocketInDefaultEnum as Sock
    from collection_walker import _write
    from materials.material_tools import check_materials_validity
    from logger import log

    model=bpy.data.collections['AH6LK_Model']
    scene=bpy.data.scenes.new('AH6LK_EDM_EXPORT');scene.collection.children.link(model)
    bpy.context.window.scene=scene
    axis=bpy.data.objects.new('AH6LK_EXPORT_AXES',None);model.objects.link(axis)
    for obj in list(model.all_objects):
        if obj!=axis and obj.parent is None:obj.parent=axis
    axis.rotation_euler.z=-math.pi/2
    scene.view_layers[0].update()
    connectors=bpy.data.collections.new('AH6LK_Connectors');model.children.link(connectors)
    for row in keys:
        key=bpy.data.objects['AH6LK_Key_'+row['id']];key.animation_data_clear()
        local_travel,press_axis_scale=press_travel(key)
        key.location.y=0;key.keyframe_insert('location',index=1,frame=100)
        key.location.y=local_travel;key.keyframe_insert('location',index=1,frame=200)
        key.animation_data.action.name=str(row['argument'])+'_AH6LK_'+row['id']
        key.location.y=0
        cap=bpy.data.objects['AH6LK_Cap_'+row['id']]
        corners=[cap.matrix_basis@Vector(v)for v in cap.bound_box]
        lo=Vector([min(v[i]for v in corners)-.00035 for i in range(3)])
        hi=Vector([max(v[i]for v in corners)+.00035 for i in range(3)])
        point=bpy.data.objects.new(row['connector'],None);connectors.objects.link(point)
        point.parent=key;point.location=(lo+hi)*.5;point.scale=(hi-lo)*.5
        point.empty_display_type='CUBE';point.empty_display_size=1
        get_edm_props(point).SPECIAL_TYPE='CONNECTOR'
        row['button_travel_world_m']=.0008
        row['button_travel_local_y_m']=local_travel
        row['press_axis_world_scale']=press_axis_scale
    scene.frame_set(100);scene.view_layers[0].update()
    for row in keys:
        point=bpy.data.objects[row['connector']];x,y,z=point.matrix_world.translation
        row['edm_centre_m']=[x,z,-y]
        row['connector_half_extents_local_m']=list(point.scale)
    graph=bpy.context.evaluated_depsgraph_get()
    for obj in list(model.all_objects):
        if obj.type!='FONT':continue
        mesh=bpy.data.meshes.new_from_object(obj.evaluated_get(graph),depsgraph=graph)
        replacement=bpy.data.objects.new(obj.name+'_EDM',mesh)
        for col in list(obj.users_collection):col.objects.link(replacement);col.objects.unlink(obj)
        replacement.parent=obj.parent;replacement.matrix_basis=obj.matrix_basis.copy()
    a.output.mkdir(parents=True);textures=a.output/'Textures';textures.mkdir()
    desc=build_material_descriptions()[DefaultMaterial.name];replacements={}
    for obj in model.all_objects:
        if obj.type!='MESH':continue
        if not obj.data.uv_layers:
            uv=obj.data.uv_layers.new(name='UVMap')
            for loop in uv.data:loop.uv=(.5,.5)
        for slot in obj.material_slots:
            old=slot.material
            if old not in replacements:
                shader=old.node_tree.nodes['Principled BSDF']
                color=tuple(shader.inputs['Base Color'].default_value)
                rough=shader.inputs['Roughness'].default_value;metal=shader.inputs['Metallic'].default_value
                mat=bpy.data.materials.new(old.name+'_EDM');mat.use_nodes=True;mat.node_tree.nodes.clear()
                output=mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
                group=mat.node_tree.nodes.new(DefaultMaterial.node_group_name);group.post_init(desc)
                group.inputs[Sock.BASE_COLOR].default_value=color
                image=bpy.data.images.new(mat.name+'_RoughMet',width=4,height=4)
                image.colorspace_settings.name='Non-Color';image.pixels[:]=[1,rough,metal,1]*16
                image.filepath_raw=str(textures/(image.name+'.tga'));image.file_format='TARGA';image.save()
                tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=image
                mat.node_tree.links.new(tex.outputs['Color'],group.inputs[Sock.ROUGH_METAL])
                mat.node_tree.links.new(group.outputs[0],output.inputs['Surface']);replacements[old]=mat
            slot.material=replacements[old]
    check_materials_validity();edm=a.output/'AH6LMFK.edm';_write(bpy.context,str(edm))
    assert not log.errors,log.errors
    assert edm.stat().st_size>10000
    # Verify names in the REAL exported model, not merely in the Lua registry.
    data=edm.read_bytes()
    assert all(row['connector'].encode()in data for row in keys)
    bpy.ops.wm.save_as_mainfile(filepath=str(a.output/'AH6LK_export_copy.blend'))
    assert hashlib.sha256(a.source.read_bytes()).hexdigest()==original
    report={'source_sha256':original,'source_unchanged':True,'keys':keys,
            'export_script_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
            'button_travel_policy':'0.8 mm world-space travel; parent scale/inverse compensated in export copy only',
            'edm_sha256':hashlib.sha256(data).hexdigest(),'exporter_commit':EXPORTER_PIN,
            'exporter_provenance':provenance,
            'exporter_version':list(exporter.bl_info['version']),
            'exporter_native_sha256':hashlib.sha256((a.exporter/'io_scene_edm/pyedm_313.pyd').read_bytes()).hexdigest(),
            'format_version':10,'export_warnings':list(log.warnings),'native_fit_and_clicks_validated':False}
    (a.output/'export_manifest.json').write_text(json.dumps(report,indent=2)+'\n')
    print('AH6LK_EXPORT_PASS',report['edm_sha256'])


if __name__=='__main__':main()
