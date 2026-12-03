"""A measured-scale, unbranded lens-shaped prop and native round-trip fixture."""
import math
from collections import Counter
from pathlib import Path
import sys

import bpy
from mathutils import Vector

SEGMENTS = 192
ASSET = "Lens | export geometry"


def material(name, rgb, metal, roughness, transmission=0, specular=.5):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.diffuse_color = (*rgb, 1)
    surface = result.node_tree.nodes.get("Principled BSDF")
    for key, value in (("Base Color", (*rgb, 1)), ("Metallic", metal), ("Roughness", roughness),
                       ("Transmission Weight", transmission), ("Specular IOR Level", specular)):
        surface.inputs[key].default_value = value
    return result


def lathe(collection, name, profile, surface, *, seal=False, rib_rows=()):
    """Profile uses (radius, height) in meters; only tagged rows carry grip teeth."""
    vertices = []
    for row, (radius, height) in enumerate(profile):
        for i in range(SEGMENTS):
            angle = math.tau * i / SEGMENTS
            depth = (0, .00085, .00085, 0)[i % 4] if row in rib_rows else 0
            vertices.append(((radius + depth) * math.cos(angle), (radius + depth) * math.sin(angle), height))
    joins = len(profile) - int(seal)
    faces = [
        (row * SEGMENTS + i, row * SEGMENTS + (i + 1) % SEGMENTS,
         ((row + 1) % len(profile)) * SEGMENTS + (i + 1) % SEGMENTS,
         ((row + 1) % len(profile)) * SEGMENTS + i)
        for row in range(joins) for i in range(SEGMENTS)
    ]
    if seal:
        faces.extend((tuple(reversed(range(SEGMENTS))), tuple(range(len(vertices) - SEGMENTS, len(vertices)))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    if mesh.validate(verbose=True):
        raise ValueError(f"Invalid generated mesh: {name}")
    mesh.update()
    edge_use = Counter(tuple(sorted(edge)) for face in mesh.polygons for edge in face.edge_keys)
    if any(count != 2 for count in edge_use.values()):
        raise ValueError(f"Open or non-manifold generated mesh: {name}")
    mesh.materials.append(surface)
    for face in mesh.polygons:
        face.use_smooth = len(face.vertices) == 4
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


def rig(collection, name, kind, position, target):
    obj = bpy.data.objects.new(name, kind)
    collection.objects.link(obj)
    obj.location = position
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()
    return obj


def build(output):
    scene = bpy.context.scene
    if not bpy.app.background or bpy.data.filepath:
        raise ValueError("Build only in an empty, background startup file")
    output.mkdir()
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    asset = bpy.data.collections.new(ASSET)
    studio = bpy.data.collections.new("Studio | excluded from export")
    for collection in (asset, studio):
        scene.collection.children.link(collection)

    black = material("Anodized barrel", (.026, .03, .035), .78, .31)
    rubber = material("Grip rubber", (.008, .008, .0075), 0, .73, specular=.24)
    steel = material("Machined mount", (.48, .51, .53), 1, .24)
    trim = material("Copper-colored index ring", (.38, .105, .046), .8, .29)
    optic = material("Tinted optical glass", (.68, .86, .80), 0, .065, transmission=1)

    lathe(asset, "Barrel shell", [(.027,.004),(.031,.005),(.034,.010),(.034,.061),(.037,.066),
        (.037,.077),(.036,.079),(.032,.079),(.031,.077),(.029,.065),(.029,.007)], black)
    lathe(asset, "Ribbed focus sleeve", [(.033,.022),(.035,.022),(.035,.024),(.035,.026),(.035,.046),
        (.035,.048),(.035,.050),(.033,.050)], rubber, rib_rows=(3,4))
    lathe(asset, "Machined stepped mount", [(.025,.0005),(.029,.0005),(.030,.0015),(.030,.0035),
        (.029,.0045),(.027,.0045),(.027,.007),(.025,.007)], steel)
    lathe(asset, "Accent ring", [(.033,.055),(.034,.055),(.0347,.0555),(.0347,.057),(.034,.0575),
        (.033,.0575)], trim)
    lathe(asset, "Recessed retaining ring", [(.030,.069),(.033,.069),(.033,.075),(.032,.076),(.029,.076),
        (.0285,.075),(.0285,.071)], black)
    lathe(asset, "Recessed light baffle", [(.0285,.065),(.0285,.0665)], rubber, seal=True)
    lathe(asset, "Convex optical element", [(.0287,.069),(.0287,.071),(.026,.072),(.020,.073),
        (.012,.0737),(.004,.074),(.0007,.07405)], optic, seal=True)
    floor = bpy.data.meshes.new("Floor")
    floor.from_pydata([(-20,-20,0),(20,-20,0),(20,20,0),(-20,20,0)], [], [(0,1,2,3)])
    floor.materials.append(material("Neutral backdrop", (.18,.192,.205), 0, .6))
    studio.objects.link(bpy.data.objects.new("Ground", floor))

    scene.unit_settings.system = "METRIC"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 840, 720
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 6
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = .22
    scene.view_settings.view_transform = "AgX"

    for name, pos, power, sizes in [
        ("Key softbox", (-.12,-.13,.19), 6, (.16,.11)),
        ("Rim strip", (.12,.07,.16), 7, (.05,.17)),
        ("Fill strip", (-.02,.15,.09), 2, (.12,.05)),
    ]:
        light = bpy.data.lights.new(name, "AREA")
        light.energy, light.shape = power, "RECTANGLE"
        light.size, light.size_y = sizes
        rig(studio, name, light, pos, (0,0,.04))
    views = {
        "hero": ((.156,-.185,.148), (0,0,.044)),
        "profile": ((-.175,.174,.083), (0,0,.041)),
    }
    for name, (pos, target) in views.items():
        camera = bpy.data.cameras.new(name)
        camera.lens, camera.clip_start = 69, .003
        rig(studio, name, camera, pos, target)
    scene.camera = bpy.data.objects["hero"]
    assert bpy.ops.wm.save_as_mainfile(filepath=str(output / "lens.blend")) == {"FINISHED"}

    for obj in asset.objects:
        obj.select_set(True)
    assert bpy.ops.export_scene.gltf(filepath=str(output / "lens.glb"), export_format="GLB",
                                    use_selection=True) == {"FINISHED"}
    for name in views:
        scene.camera = bpy.data.objects[name]
        scene.render.filepath = str(output / f"{name}.png")
        assert bpy.ops.render.render(write_still=True) == {"FINISHED"}


def geometry(objects):
    parts = [obj for obj in objects if obj.type == "MESH"]
    graph = bpy.context.evaluated_depsgraph_get()
    bounds = [[float("inf"), float("-inf")] for _ in range(3)]
    names = set()
    for obj in parts:
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        try:
            assert mesh.vertices and mesh.polygons and mesh.materials[0]
            names.add(mesh.materials[0].name)
            for vertex in mesh.vertices:
                for axis, value in enumerate(evaluated.matrix_world @ vertex.co):
                    bounds[axis][0] = min(value, bounds[axis][0])
                    bounds[axis][1] = max(value, bounds[axis][1])
        finally:
            evaluated.to_mesh_clear()
    return len(parts), names, bounds


def check(output):
    assert bpy.ops.wm.open_mainfile(filepath=str(output / "lens.blend"), use_scripts=False) == {"FINISHED"}
    scene = bpy.context.scene
    assert scene.unit_settings.system == "METRIC" and scene.camera.name == "hero"
    count, materials, bounds = geometry(bpy.data.collections[ASSET].objects)
    assert (count, len(materials)) == (7, 5)
    assert abs(bounds[0][1] - bounds[0][0] - .074) < .00005
    assert abs(bounds[2][1] - bounds[2][0] - .0785) < .00005
    for name in ("hero", "profile"):
        img = bpy.data.images.load(str(output / f"{name}.png"), check_existing=False)
        assert tuple(img.size) == (840, 720)
        center = (360 * 840 + 420) * 4
        edge = (45 * 840 + 45) * 4
        assert sum(abs(a-b) for a,b in zip(img.pixels[center:center+3], img.pixels[edge:edge+3])) > .04
        bpy.data.images.remove(img)
    print("BLEND", count, sorted(materials), bounds)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assert bpy.ops.import_scene.gltf(filepath=str(output / "lens.glb")) == {"FINISHED"}
    other_count, other_materials, other_bounds = geometry(bpy.context.scene.objects)
    assert (other_count, other_materials) == (count, materials)
    assert all(abs(a-b) < .00005 for x,y in zip(bounds, other_bounds) for a,b in zip(x,y))
    assert not [obj for obj in bpy.context.scene.objects if obj.type != "MESH"]
    optics = bpy.data.materials["Tinted optical glass"].node_tree.nodes.get("Principled BSDF")
    assert optics.inputs["Transmission Weight"].default_value > .99
    print("GLB reimport: parts, material names, optical transmission and measured bounds match")


if __name__ == "__main__":
    action, folder = sys.argv[sys.argv.index("--") + 1:]
    {"build": build, "check": check}[action](Path(folder).resolve())
