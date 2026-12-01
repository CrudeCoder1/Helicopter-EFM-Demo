"""Derive cockpit rigging from the saved approved Blender model, not estimates."""
import math

import bpy
from mathutils import Matrix,Vector

P=Matrix(((0,1,0,0),(0,0,1,0),(1,0,0,0),(0,0,0,1)))


def extract(scene,head):
    n='AH6LL_'+head+'_';root=bpy.data.objects[n+'Assembly'];root['fold']=0.;root.update_tag()
    scene.view_layers[0].update();screen=bpy.data.objects[n+'VIDEO_CENTRE'];pin=bpy.data.objects[n+'CaptivePinUpper']
    origin=P@root.matrix_world.translation;centre=P@screen.matrix_world.translation
    rotation=P.to_3x3()@screen.matrix_world.to_3x3()@P.to_3x3().inverted()
    angle=math.atan2(rotation[1][0],rotation[0][0])
    assert max(abs(rotation[i][j]-Matrix.Rotation(angle,3,'Z')[i][j])for i in range(3)for j in range(3))<1e-6,'Unexpected compound screen pose'
    # Native trial 01 measured ccIndicator's fallback point as {1+sx,sy,sz}:
    # the one-metre default is NOT rotated. rz_l is opposite-signed DEGREES,
    # unlike the mathematical aperture matrix (radians, right-handed).
    indication=centre-Vector((1,0,0))
    indicator=dict(zip(('sx_l','sy_l','sz_l'),indication))
    indicator.update(rx_l=0,ry_l=0,rz_l=-math.degrees(angle),sw=.2032,sh=.1524)
    control=bpy.data.objects[n+'Control_MODE'];detents={}
    for name in ('OFF','NT','DAY'):
        label=bpy.data.objects[n+'Mode_'+name]
        local=control.matrix_world.inverted()@label.matrix_world.translation
        angle=math.atan2(local.x,local.z)
        # Exported dial animation is -135..+135 degrees, not logical 0/1/2.
        value=(angle+math.pi*.75)/(math.pi*1.5)
        assert 0<=value<=1,'Selector label outside exported dial sweep'
        detents[name]=value
    return {'head':head,'root_native_m':list(origin),'aperture_native_m':list(centre),
        'aperture_basis_native':[list(row)for row in rotation],
        'pin_native_m':list(P@pin.matrix_world.translation),'indicator':indicator,
        'mode_detent_arguments':detents,
        'installation_tilt_degrees':scene.get('installation_tilt_degrees',scene.get('aft_degrees'))}


def export_pose(scene,head):
    """Remove ONLY aircraft translation and apply the established EDM basis."""
    n='AH6LL_'+head+'_';root=bpy.data.objects[n+'Assembly'];top=bpy.data.objects[n+'AftTilt']
    anchor=root.matrix_world.translation.copy();world=top.matrix_world.copy()
    transform=Matrix.Rotation(-math.pi/2,4,'Z')@Matrix.Translation(-anchor)
    top.parent=None;top.matrix_parent_inverse=Matrix.Identity(4);top.matrix_basis=transform@world
    scene.view_layers[0].update()
    return transform


def add_upper_hinge_pick(scene,head,collection):
    """Add a fixed upper-assembly hotspot; retain the original pin hotspot."""
    n='AH6LL_'+head+'_';root=bpy.data.objects[n+'Assembly'];inverse=root.matrix_world.inverted()
    points=[]
    for obj in collection.all_objects:
        if obj.type=='MESH'and obj.get('role')=='fixed'and'Upper'in obj.name:
            points.extend(inverse@obj.matrix_world@Vector(v)for v in obj.bound_box)
    assert points,'Saved upper fixed hinge geometry required'
    low=Vector([min(p[i]for p in points)-.002 for i in range(3)])
    high=Vector([max(p[i]for p in points)+.002 for i in range(3)])
    # MODE's pick box rotates with its dial. Leave clearance for its entire
    # radial envelope, not just its current orientation, to prevent wrong picks.
    mode=bpy.data.objects[n+'PNT_MODE'];modeCentre=inverse@mode.matrix_world.translation
    basis=(inverse@mode.matrix_world).to_3x3()
    radius=max(math.hypot((basis@Vector((x,0,z))).x,(basis@Vector((x,0,z))).z)for x in (-1,1)for z in (-1,1))
    low.z=max(low.z,modeCentre.z+radius+.001)
    assert all(high[i]>low[i]for i in range(3))
    centre=(low+high)/2;half=(high-low)/2
    obj=bpy.data.objects.new(n+'PNT_FOLD_HINGE',None);collection.objects.link(obj)
    obj.parent=root;obj.matrix_parent_inverse=Matrix.Identity(4)
    obj.matrix_basis=Matrix.Translation(centre)@Matrix.Diagonal((*half,1))
    obj.empty_display_type='CUBE';obj.empty_display_size=1;obj['role']='connector';obj['fixed_upper_hinge_pick']=True
    scene.view_layers[0].update()
    return {'connector':'AH6LL_PNT_FOLD_HINGE','root_local_min':list(low),'root_local_max':list(high),
        'native_centre_m':list(P@obj.matrix_world.translation),'original_pin_hotspot_preserved':True,
        'mode_sweep_clearance_m':low.z-modeCentre.z-radius}
