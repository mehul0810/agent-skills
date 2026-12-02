# Run only in background Blender. Dimensions in metres; Z is up.
import bpy, math, os, sys
from mathutils import Vector
args = sys.argv[sys.argv.index('--') + 1:]
out = args[0]
shade_radius = float(args[1]) if len(args) > 1 else 0.42
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
def material(name, color, rough):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.roughness=rough
    return m
teal=material('enamel',(0.12,0.28,0.26),0.35)
metal=material('brass',(0.55,0.41,0.20),0.38)
bulb=material('glass',(1.0,0.79,0.40),0.20)
def finish(name,mat):
    ob=bpy.context.object; ob.name=name; ob.data.materials.append(mat)
    return ob
# Wall plate, bolt heads and curved swan-neck tube meet at their endpoints.
bpy.ops.mesh.primitive_cube_add(size=1, location=(0,0,0)); ob=finish('wall_plate',metal); ob.scale=(0.08,0.30,0.38); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
for y in [-0.10,0.10]:
    for z in [-0.13,0.13]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8,ring_count=4,radius=0.025,location=(-0.05,y,z)); finish('bolt',teal)
curve=bpy.data.curves.new('curved_arm','CURVE'); curve.dimensions='3D'; curve.resolution_u=12; curve.bevel_depth=0.045; curve.bevel_resolution=3
spl=curve.splines.new('BEZIER'); spl.bezier_points.add(2)
for p,co in zip(spl.bezier_points,[(0,0,0.04),(-0.35,0,0.38),(-0.78,0,0.22)]): p.co=co; p.handle_left_type='AUTO'; p.handle_right_type='AUTO'
ob=bpy.data.objects.new('swan_neck',curve); bpy.context.collection.objects.link(ob); ob.data.materials.append(teal); bpy.context.view_layer.objects.active=ob; ob.select_set(True); bpy.ops.object.convert(target='MESH'); ob.select_set(False)
# Broad flared enamel shade, visible warm lens, rim and guard.
bpy.ops.mesh.primitive_cone_add(vertices=24,radius1=shade_radius,radius2=0.10,depth=0.25,location=(-0.78,0,0.08)); finish('shade',teal)
bpy.ops.mesh.primitive_cylinder_add(vertices=24,radius=shade_radius*0.88,depth=0.035,location=(-0.78,0,-0.055)); finish('diffuser',bulb)
bpy.ops.mesh.primitive_torus_add(major_segments=24,minor_segments=8,location=(-0.78,0,-0.08),major_radius=shade_radius*0.93,minor_radius=0.025); finish('shade_rim',metal)
for angle in [0,math.pi/2]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=8,radius=0.012,depth=shade_radius*1.75,location=(-0.78,0,-0.09),rotation=(math.pi/2,0,angle)); finish('lens_guard',metal)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out,'district_lamp.blend'))
bpy.ops.wm.obj_export(filepath=os.path.join(out,'district_lamp.obj'),export_selected_objects=False,export_materials=True,export_normals=True,export_uv=True,export_triangulated_mesh=True,forward_axis='NEGATIVE_Z',up_axis='Y')
print('LAMP_EXPORTED', shade_radius)
