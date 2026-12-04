"""Small original articulated contact fixture; not a human or cloth-simulation benchmark."""
import json
import math
from pathlib import Path
import sys

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FRAMES = 52
SEAT_TOP = .60
WHEEL_RADIUS = .15
TOLERANCE = .002
START_X = 1.0


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def cube(name, center, half):
    bpy.ops.mesh.primitive_cube_add(size=2, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = half
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return obj


def assign_material(obj, name, color, roughness=.55):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    surface = mat.node_tree.nodes.get('Principled BSDF')
    surface.inputs['Base Color'].default_value = (*color, 1)
    surface.inputs['Roughness'].default_value = roughness
    obj.data.materials.append(mat)


def bind_to_bone(obj, rig, bone_name):
    obj.parent = rig
    group = obj.vertex_groups.new(name=bone_name)
    group.add(list(range(len(obj.data.vertices))), 1, 'REPLACE')
    modifier = obj.modifiers.new('Armature deformation', 'ARMATURE')
    modifier.object = rig


def key(obj, data_path, frame, value):
    setattr(obj, data_path, value)
    obj.keyframe_insert(data_path=data_path, frame=frame)


def set_linear():
    for action in bpy.data.actions:
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for point in curve.keyframe_points:
                            point.interpolation = 'LINEAR'


def camera_at(scene):
    data = bpy.data.cameras.new('Diagnostic camera')
    cam = bpy.data.objects.new('Diagnostic camera', data)
    scene.collection.objects.link(cam)
    cam.location = (3.5, -5.2, 2.6)
    cam.rotation_euler = (Vector((.3, 0, 1.0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    data.type = 'ORTHO'
    data.ortho_scale = 3.7
    scene.camera = cam
    light = bpy.data.lights.new('Diagnostic area', 'AREA')
    light.energy = 500
    light.size = 5
    obj = bpy.data.objects.new(light.name, light)
    scene.collection.objects.link(obj)
    obj.location = (1, -3, 4)
    obj.rotation_euler = (Vector((.3, 0, 1)) - obj.location).to_track_quat('-Z', 'Y').to_euler()


def build(out):
    require(bpy.app.background and not bpy.data.filepath, 'A clean background startup is required')
    out.mkdir()
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.frame_start, scene.frame_end = 1, FRAMES
    bpy.ops.object.armature_add()
    rig = bpy.context.object
    rig.name = 'Proxy rig'
    bpy.ops.object.mode_set(mode='EDIT')
    arm = rig.data
    arm.edit_bones.remove(arm.edit_bones[0])
    definitions = {
        'root': ((0,0,0), (0,0,.82), None),
        'pelvis': ((0,0,.82), (0,0,1.02), 'root'),
        'thigh': ((0,0,.82), (0,0,.42), 'pelvis'),
        'shin': ((0,0,.42), (0,0,.07), 'thigh'),
        'head': ((0,0,1.02), (0,0,1.72), 'pelvis'),
    }
    for name, (head, tail, parent) in definitions.items():
        bone = arm.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    pelvis = cube('Pelvis contact proxy', (0,0,.92), (.13,.13,.10))
    bind_to_bone(pelvis, rig, 'pelvis')
    assign_material(pelvis, 'Skin proxy', (.44,.25,.17))
    thigh = cube('Thigh proxy', (0,0,.62), (.065,.07,.20))
    bind_to_bone(thigh, rig, 'thigh')
    shin = cube('Shin proxy', (0,0,.245), (.05,.05,.175))
    bind_to_bone(shin, rig, 'shin')
    torso = cube('Torso proxy', (0,0,1.235), (.12,.095,.215))
    bind_to_bone(torso, rig, 'head')
    assign_material(torso, 'Torso proxy', (.16,.19,.21))
    head = cube('Head proxy', (0,0,1.55), (.09,.08,.12))
    bind_to_bone(head, rig, 'head')
    # Geometry is an independent visible layer and shape key, not a cloth simulator.
    skirt = cube('Separate garment proxy', (0,0,.99), (.15,.15,.06))
    bind_to_bone(skirt, rig, 'pelvis')
    assign_material(skirt, 'Garment proxy', (.05,.10,.20))
    skirt.shape_key_add(name='Basis')
    drape = skirt.shape_key_add(name='Drape')
    for vert in drape.data:
        if vert.co.z < 0:
            vert.co.y -= .035
    for frame, value in [(1,0),(13,0),(19,1),(25,0),(31,.65),(37,0),(52,0)]:
        key(drape, 'value', frame, value)
    hair = cube('Hair proxy', (0,0,1.70), (.105,.09,.035))
    bind_to_bone(hair, rig, 'head')
    assign_material(hair, 'Hair proxy', (.025,.014,.01))
    seat = cube('Chair seat proxy', (0,0,.55), (.28,.25,.05))
    assign_material(seat, 'Chair proxy', (.18,.17,.15))
    wheel = bpy.data.objects.new('Steering wheel center', None)
    scene.collection.objects.link(wheel)
    wheel.location = (1.3,0,1.04)
    bpy.ops.mesh.primitive_torus_add(major_segments=48, minor_segments=8, location=wheel.location,
                                    major_radius=WHEEL_RADIUS, minor_radius=.008)
    rim = bpy.context.object
    rim.name = 'Wheel visual proxy'
    rim.parent = wheel
    rim.matrix_parent_inverse = wheel.matrix_world.inverted()
    finger = cube('Finger contact proxy', (0,0,0), (.015,.012,.012))
    finger.parent = wheel
    assign_material(finger, 'Finger proxy', (.44,.25,.17))
    for frame, x in [(1,WHEEL_RADIUS+.095),(36,WHEEL_RADIUS+.095),
                     (40,WHEEL_RADIUS+.015),(48,WHEEL_RADIUS+.015),(52,WHEEL_RADIUS+.095)]:
        key(finger, 'location', frame, (x,0,0))
    for frame, angle in [(1,0),(40,0),(44,.35),(48,.7),(52,.7)]:
        key(wheel, 'rotation_euler', frame, (0,0,angle))
    root = rig.pose.bones['root']
    thigh_bone = rig.pose.bones['thigh']
    shin_bone = rig.pose.bones['shin']
    for bone in (root, thigh_bone, shin_bone):
        bone.rotation_mode = 'XYZ'
    # Timeline: sprint-to-stop, sit-to-rise, squat-to-stand, grip-turn-release.
    poses = [(1,START_X,0,.65,-.45),(4,START_X,0,-.55,.6),(8,START_X,0,.4,-.3),
             (12,START_X,0,0,0),(13,0,0,0,0),(19,0,-.22,1.1,-1.15),
             (25,0,0,0,0),(31,START_X,-.20,.9,-1.1),(37,START_X,0,0,0),
             (52,START_X,0,0,0)]
    for frame, x, z, thigh_angle, shin_angle in poses:
        key(rig, 'location', frame, (x,0,z))
        key(thigh_bone, 'rotation_euler', frame, (thigh_angle,0,0))
        key(shin_bone, 'rotation_euler', frame, (shin_angle,0,0))
    set_linear()
    camera_at(scene)
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 8
    scene.render.threads_mode = 'FIXED'
    scene.render.threads = 6
    scene.render.resolution_x, scene.render.resolution_y = 480, 420
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.world.color = (.08,.08,.08)
    scene.frame_set(1)
    require(bpy.ops.wm.save_as_mainfile(filepath=str(out/'character-proxy.blend')) == {'FINISHED'}, 'Save failed')
    for frame in (4, 19, 31, 44):
        # Evaluate every intervening frame; no videos or foreground window.
        scene.frame_set(frame)
        scene.render.filepath = str(out/f'frame-{frame:02}.png')
        require(bpy.ops.render.render(write_still=True) == {'FINISHED'}, f'Render failed at {frame}')


def vertices_world(obj, graph):
    evaluated = obj.evaluated_get(graph)
    mesh = evaluated.to_mesh()
    try:
        return [evaluated.matrix_world @ v.co for v in mesh.vertices]
    finally:
        evaluated.to_mesh_clear()


def bounds(verts):
    return [(min(v[i] for v in verts), max(v[i] for v in verts)) for i in range(3)]


def seat_penetration(pelvis, seat):
    # Positive Z depth only when horizontal AABBs overlap.
    overlap = all(min(pelvis[i][1], seat[i][1]) > max(pelvis[i][0], seat[i][0]) for i in (0,1))
    return max(0.0, seat[2][1] - pelvis[2][0]) if overlap else 0.0


def evaluated_surface(obj, graph):
    evaluated = obj.evaluated_get(graph)
    mesh = evaluated.to_mesh()
    try:
        vertices = [evaluated.matrix_world @ vertex.co for vertex in mesh.vertices]
        faces = [tuple(poly.vertices) for poly in mesh.polygons]
        require(vertices and faces, f'{obj.name}: contact surface is empty')
        return vertices, BVHTree.FromPolygons(vertices, faces)
    finally:
        evaluated.to_mesh_clear()


def grip_gap(finger, rim, graph):
    # Use evaluated surfaces in world space so wheel tilt, transforms and the
    # actual proxy thickness participate. This is not a finger IK or skin test.
    finger_verts, finger_tree = evaluated_surface(finger, graph)
    rim_verts, rim_tree = evaluated_surface(rim, graph)
    if finger_tree.overlap(rim_tree):
        return 0.0
    distances = []
    for verts, other in ((finger_verts, rim_tree), (rim_verts, finger_tree)):
        for vertex in verts:
            nearest = other.find_nearest(vertex)
            if nearest is not None:
                distances.append(nearest[3])
    require(distances, 'Cannot measure steering contact')
    return min(distances)


def check(out):
    require(bpy.ops.wm.open_mainfile(filepath=str(out/'character-proxy.blend'), use_scripts=False) == {'FINISHED'}, 'Reopen failed')
    scene = bpy.context.scene
    require(scene.unit_settings.system == 'METRIC', 'Expected metric units')
    rig = bpy.data.objects['Proxy rig']
    pelvis = bpy.data.objects['Pelvis contact proxy']
    skirt = bpy.data.objects['Separate garment proxy']
    hair = bpy.data.objects['Hair proxy']
    seat = bpy.data.objects['Chair seat proxy']
    finger = bpy.data.objects['Finger contact proxy']
    rim = bpy.data.objects['Wheel visual proxy']
    require(len(rig.data.bones) == 5 and len({pelvis.data, skirt.data, hair.data}) == 3, 'Expected separate rig-driven meshes')
    thigh_angles, z_bottoms, drapes, drape_extents, errors, hair_centers = {}, {}, {}, {}, {}, {}
    observed = []
    for frame in range(1, FRAMES+1):
        scene.frame_set(frame)
        graph = bpy.context.evaluated_depsgraph_get()
        p = bounds(vertices_world(pelvis, graph))
        s = bounds(vertices_world(seat, graph))
        z_bottoms[frame] = p[2][0]
        drapes[frame] = skirt.data.shape_keys.key_blocks['Drape'].value
        drape_extents[frame] = bounds(vertices_world(skirt, graph))[1][0]
        hair_verts = vertices_world(hair, graph)
        hair_centers[frame] = sum(v.z for v in hair_verts)/len(hair_verts)
        thigh_angles[frame] = rig.pose.bones['thigh'].rotation_euler.x
        errors[frame] = grip_gap(finger, rim, graph)
        penetration = seat_penetration(p, s)
        require(penetration <= TOLERANCE, f'Seat penetration {penetration:.5f}m at frame {frame}')
        if frame in (4,12,19,25,31,37,40,44,48,52):
            observed.append({'frame':frame, 'pelvis_bottom_m':round(z_bottoms[frame],5),
                             'drape':round(drapes[frame],4), 'grip_error_m':round(errors[frame],5)})
    require(abs(thigh_angles[4]-thigh_angles[12]) > .4, 'Sprint-to-stop did not change thigh pose')
    require(abs(z_bottoms[19]-SEAT_TOP) <= TOLERANCE, 'Seated contact missed seat top')
    require(z_bottoms[25]-z_bottoms[19] > .20, 'Sit-to-rise did not lift pelvis')
    require(z_bottoms[37]-z_bottoms[31] > .18, 'Squat-to-stand did not lift pelvis')
    require(drapes[19] > .95 and drapes[31] > .60 and drapes[37] < .01, 'Garment shape key did not change with poses')
    require(drape_extents[25] - drape_extents[19] > .03, 'Evaluated garment proxy did not change shape')
    require(hair_centers[25]-hair_centers[19] > .20, 'Hair proxy did not follow head')
    require(all(errors[f] < TOLERANCE for f in range(40,49)), 'Finger proxy lost steering contact during turn')
    require(errors[52] > .07, 'Finger proxy did not release')
    # Controls must fail under known mistakes, not merely return different numbers.
    scene.frame_set(19)
    graph = bpy.context.evaluated_depsgraph_get()
    p = bounds(vertices_world(pelvis, graph))
    s = bounds(vertices_world(seat, graph))
    shifted = list(p)
    shifted[2] = (p[2][0]-.04, p[2][1]-.04)
    require(seat_penetration(shifted, s) > .035, 'Penetration control did not detect collision')
    require(all((out/f'frame-{frame:02}.png').is_file() for frame in (4,19,31,44)), 'Missing diagnostic still')
    result = {
        'status':'passed', 'units':'meters', 'frames_evaluated_sequentially':FRAMES,
        'observations':observed, 'grip_error_measurement':'evaluated 3D proxy surface gap (meters); zero on surface intersection',
        'negative_controls':['pelvis 0.04m through chair seat'],
        'limitations':['original rigid proxies, not a photorealistic person', 'garment shape key, not cloth simulation',
                       'hair proxy bound to head, not simulated hair', 'finger proxy parented to wheel, not hand IK or skin contact',
                       'AABB chair test covers pelvis proxy only',
                       'grip uses proxy surface overlap and vertex-to-surface distances; not exact edge-to-edge distance, containment, or contact forces',
                       'no target game or physical input tested']
    }
    print('CHARACTER_PROXY_RESULT '+json.dumps(result, sort_keys=True))


if __name__ == '__main__':
    action, folder = sys.argv[sys.argv.index('--')+1:]
    {'build':build, 'check':check}[action](Path(folder).resolve())
