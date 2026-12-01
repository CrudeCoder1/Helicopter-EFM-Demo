"""Export one display from its final editable source, without installation."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys

import bpy
from mathutils import Matrix

HERE=Path(__file__).resolve().parent;sys.path.insert(0,str(HERE));from schema import load,digest
from edm_exporter import load_exporter
PIN='8562a71d07707a3194ddee4ad1fcf8e4a44ab50b'


def connector_names(data):
    assert data[:5]==b'EDM\x0a\0';end=9+struct.unpack_from('<I',data,5)[0]
    pool=data[9:end].split(b'\0');marker=struct.pack('<II',2,pool.index(b'CONNECTORS'))
    pos=data.index(marker,end)+8;count=struct.unpack_from('<I',data,pos)[0];pos+=4
    assert count in (23,24);names=[]
    for _ in range(count):
        tag,length=struct.unpack_from('<II',data,pos);pos+=8
        assert tag==pool.index(b'model::Connector')and 0<length<100
        names.append(data[pos:pos+length].decode('ascii'));pos+=length+16
    assert len(set(names))==count;return names


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--source',required=True,type=Path)
    p.add_argument('--output',required=True,type=Path);p.add_argument('--exporter',required=True,type=Path)
    p.add_argument('--head',required=True,choices=('PILOT','COPILOT'))
    a=p.parse_args(sys.argv[sys.argv.index('--')+1:]);spec=load();out=a.output.resolve()
    assert not out.exists();source_hash=hashlib.sha256(a.source.read_bytes()).hexdigest()
    assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=a.exporter,text=True).strip()==PIN
    bpy.ops.wm.open_mainfile(filepath=str(a.source.resolve()));load_exporter(a.exporter.resolve())
    authoring_scene=bpy.data.scenes.get('Display') or bpy.data.scenes.get('AH6LL_Original_Review')
    user_rig=None
    if authoring_scene and authoring_scene.get('runtime_layout_requires_adaptation',False):
        bpy.context.window.scene=authoring_scene
        from user_rig import extract
        user_rig=extract(authoring_scene,a.head)
    from objects_custom_props import get_edm_props
    from materials.materials import build_material_descriptions
    from materials.material_default import DefaultMaterial
    from materials.material_tools import check_materials_validity
    from collection_walker import _write
    from enums import NodeSocketInDefaultEnum as Sock
    from logger import log
    model=bpy.data.collections['AH6LL_'+a.head];n='AH6LL_'+a.head+'_'
    scene=bpy.data.scenes.new('AH6LL_EXPORT');scene.collection.children.link(model);bpy.context.window.scene=scene
    root=bpy.data.objects[n+'Assembly'];root['fold']=0.;root.update_tag();scene.view_layers[0].update()
    hinge_pick=None
    if spec.get('fold_hinge_connector'):
        from user_rig import add_upper_hinge_pick
        hinge_pick=add_upper_hinge_pick(scene,a.head,model)
    if user_rig:
        from user_rig import export_pose
        export_pose(scene,a.head)
    else:
        root.matrix_basis=Matrix.Identity(4);root.rotation_euler.z=-math.pi/2
    pivot=bpy.data.objects[n+'Hinge'];pivot.animation_data_clear();pivot.rotation_euler=(0,0,0)
    for frame,angle in ((100,0),(200,(1 if a.head=='PILOT'else-1)*math.pi/2)):
        pivot.rotation_euler.z=angle;pivot.keyframe_insert('rotation_euler',index=2,frame=frame)
    pivot.animation_data.action.name='929_MFDL_FOLD'
    for row in spec['controls']:
        obj=bpy.data.objects[n+'Control_'+row['key']];obj.animation_data_clear()
        if row['kind']=='button':
            for frame,travel in ((100,0),(200,.0009)):
                obj.location.y=travel;obj.keyframe_insert('location',index=1,frame=frame)
        else:
            for frame,angle in ((100,-math.pi*.75),(200,math.pi*.75)):
                obj.rotation_euler.y=angle;obj.keyframe_insert('rotation_euler',index=1,frame=frame)
        obj.animation_data.action.name=str(row['argument'])+'_MFDL_'+row['key']
    # Native indicator owns the aperture: never export an opaque preview pane.
    pane=bpy.data.objects[n+'BlankReviewScreen']
    for col in list(pane.users_collection):col.objects.unlink(pane)
    for obj in model.all_objects:
        if obj.get('role')=='connector':get_edm_props(obj).SPECIAL_TYPE='CONNECTOR'
    scene.frame_set(100);scene.view_layers[0].update();graph=bpy.context.evaluated_depsgraph_get()
    for obj in list(model.all_objects):
        if obj.type=='FONT':
            mesh=bpy.data.meshes.new_from_object(obj.evaluated_get(graph),depsgraph=graph)
            replacement=bpy.data.objects.new(obj.name+'_EDM',mesh)
            for key in obj.keys():replacement[key]=obj[key]
            for col in list(obj.users_collection):col.objects.link(replacement);col.objects.unlink(obj)
            replacement.parent=obj.parent;replacement.matrix_basis=obj.matrix_basis.copy()
    for obj in model.all_objects:obj.name=obj.name.replace(n,'AH6LL_',1)
    out.mkdir(parents=True);textures=out/'Textures';textures.mkdir()
    desc=build_material_descriptions()[DefaultMaterial.name];replacements={}
    for obj in model.all_objects:
        if obj.type!='MESH':continue
        if not obj.data.uv_layers:
            uv=obj.data.uv_layers.new(name='UVMap')
            for loop in uv.data:loop.uv=(.5,.5)
        for slot in obj.material_slots:
            old=slot.material
            if old not in replacements:
                shader=old.node_tree.nodes.get('Principled BSDF');assert shader
                mat=bpy.data.materials.new(old.name+'_EDM');mat.use_nodes=True;mat.node_tree.nodes.clear()
                output=mat.node_tree.nodes.new('ShaderNodeOutputMaterial')
                group=mat.node_tree.nodes.new(DefaultMaterial.node_group_name);group.post_init(desc)
                group.inputs[Sock.BASE_COLOR].default_value=tuple(shader.inputs['Base Color'].default_value)
                image=bpy.data.images.new(mat.name+'_RoughMet',width=4,height=4);image.colorspace_settings.name='Non-Color'
                image.pixels[:]=[1,shader.inputs['Roughness'].default_value,shader.inputs['Metallic'].default_value,1]*16
                image.filepath_raw=str(textures/(image.name+'.tga'));image.file_format='TARGA';image.save()
                tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=image
                mat.node_tree.links.new(tex.outputs['Color'],group.inputs[Sock.ROUGH_METAL])
                mat.node_tree.links.new(group.outputs[0],output.inputs['Surface'])
                if old.name=='AH6LL_Legend':
                    group.inputs[Sock.EMISSIVE].default_value=(.55,.70,.50,1)
                    for frame,value in ((100,0.),(200,1.)):
                        group.inputs[Sock.EMISSIVE_VALUE].default_value=value
                        group.inputs[Sock.EMISSIVE_VALUE].keyframe_insert('default_value',frame=frame)
                    mat.node_tree.animation_data.action.name='971_MFDL_PANEL_ILLUMINATION'
                replacements[old]=mat
            slot.material=replacements[old]
            if old.name=='AH6LL_Legend':get_edm_props(obj).EMISSIVE_ARG=971
    scene.frame_set(100);scene.view_layers[0].update();check_materials_validity()
    shape='AH6LL_MFD_'+a.head;edm=out/(shape+'.edm');_write(bpy.context,str(edm));assert not log.errors,log.errors
    names=connector_names(edm.read_bytes())
    expected={'AH6LL_PNT_'+r['key']for r in spec['controls']}|{'AH6LL_VIDEO_CENTRE','AH6LL_PNT_FOLD_NUT'}
    if hinge_pick:expected.add('AH6LL_'+spec['fold_hinge_connector'])
    assert set(names)==expected
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'export_copy.blend'),check_existing=False)
    assert hashlib.sha256(a.source.read_bytes()).hexdigest()==source_hash
    report={'result':'passed','head':a.head,'shape':shape,'source_sha256':source_hash,'schema_sha256':digest(),
        'source':str(a.source.resolve()),'user_rig':user_rig,'tilt_preserved':bool(user_rig),
        'edm_sha256':hashlib.sha256(edm.read_bytes()).hexdigest(),'connectors':names,'connector_count':len(names),'upper_hinge_pick':hinge_pick,
        'aperture_m':spec['active_m'],'fold_argument':929,'panel_emissive_argument':971,
        'control_arguments':[r['argument']for r in spec['controls']],
        'exporter_pin':PIN,'source_unchanged':True,'native_fit_validated':False,'installed':False,
        'warnings':log.warnings,'scope':'Candidate EDM export and exact connector inventory only; native picking/lighting not yet verified'}
    (out/'export_manifest.json').write_text(json.dumps(report,indent=2)+'\n');print('AH6LL_EDM_PASS',json.dumps(report))


if __name__=='__main__':main()
