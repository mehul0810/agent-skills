"""A measured-scale, unbranded lens-shaped prop and native round-trip fixture."""
import hashlib
import json
import math
from array import array
from collections import Counter
from pathlib import Path
import sys

import bpy
from mathutils import Vector

SEGMENTS = 192
ASSET = "Lens | export geometry"
VIEW_NAMES = ("hero", "profile")
MATERIAL_INPUTS = ("Base Color", "Metallic", "Roughness", "Transmission Weight", "Specular IOR Level")
GEOMETRY_TOLERANCE = .00005


def file_digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def matrix_values(matrix):
    return [value for row in matrix for value in row]


def camera_state(scene, camera):
    return {
        "camera": camera.name,
        "frame": scene.frame_current,
        "world_matrix": matrix_values(camera.matrix_world),
        "lens_mm": camera.data.lens,
        "resolution": [scene.render.resolution_x, scene.render.resolution_y],
    }


def material(name, rgb, metal, roughness, transmission=0, specular=.5):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.diffuse_color = (*rgb, 1)
    surface = result.node_tree.nodes.get("Principled BSDF")
    for key, value in zip(MATERIAL_INPUTS, ((*rgb, 1), metal, roughness, transmission, specular), strict=True):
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
    receipt = {"version": 1, "source_sha256": file_digest(output / "lens.blend"), "views": {}}
    for name in VIEW_NAMES:
        scene.camera = bpy.data.objects[name]
        bpy.context.view_layer.update()
        image_path = output / f"{name}.png"
        scene.render.filepath = str(image_path)
        assert bpy.ops.render.render(write_still=True) == {"FINISHED"}
        receipt["views"][name] = {**camera_state(scene, scene.camera), "sha256": file_digest(image_path)}
    (output / "renders.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")


def parts_snapshot(objects):
    graph = bpy.context.evaluated_depsgraph_get()
    parts = {}
    for obj in objects:
        if obj.type != "MESH":
            raise ValueError(f"Unexpected export object: {obj.name}")
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        try:
            # This fixture uses exactly one assigned Principled material per part.
            if not mesh.vertices or not mesh.polygons or len(mesh.materials) != 1 or not mesh.materials[0]:
                raise ValueError(f"Missing geometry or material assignment: {obj.name}")
            material = mesh.materials[0]
            tree = material.node_tree
            surface = next((node for node in tree.nodes if node.type == "BSDF_PRINCIPLED"), None) if tree else None
            if surface is None:
                raise ValueError(f"Missing Principled material: {obj.name}")
            values = [*surface.inputs["Base Color"].default_value]
            values.extend(surface.inputs[key].default_value for key in MATERIAL_INPUTS[1:])
            bounds = [[math.inf, -math.inf] for _ in range(3)]
            for vertex in mesh.vertices:
                for axis, value in enumerate(evaluated.matrix_world @ vertex.co):
                    if not math.isfinite(value):
                        raise ValueError(f"Non-finite vertex position: {obj.name}")
                    bounds[axis][0] = min(value, bounds[axis][0])
                    bounds[axis][1] = max(value, bounds[axis][1])
            parts[obj.name] = {
                "material": material.name, "shader": values,
                "transform": matrix_values(evaluated.matrix_world),
                "bounds": [value for axis in bounds for value in axis],
            }
        finally:
            evaluated.to_mesh_clear()
    return parts


def compare_parts(expected, imported):
    if expected.keys() != imported.keys():
        raise ValueError(f"GLB part names differ: missing {sorted(expected.keys() - imported.keys())}, "
                         f"unexpected {sorted(imported.keys() - expected.keys())}")
    for name, source in expected.items():
        target = imported[name]
        if target["material"] != source["material"]:
            raise ValueError(f"{name}: material assignment changed from {source['material']} to {target['material']}")
        for key, tolerance in (("shader", 1e-5), ("transform", 1e-6), ("bounds", GEOMETRY_TOLERANCE)):
            if not all(math.isclose(a, b, rel_tol=0, abs_tol=tolerance)
                       for a, b in zip(source[key], target[key], strict=True)):
                raise ValueError(f"{name}: {key} differs after GLB reimport")


def check_renders(output, scene):
    receipt = json.loads((output / "renders.json").read_text(encoding="utf-8"))
    if receipt["version"] != 1 or receipt["source_sha256"] != file_digest(output / "lens.blend"):
        raise ValueError("Render receipt does not match the saved .blend")
    if receipt["views"].keys() != set(VIEW_NAMES):
        raise ValueError("Render receipt is missing or has unexpected views")
    seen_pixels = set()
    seen_cameras = set()
    for name in VIEW_NAMES:
        camera = scene.objects[name]
        state = camera_state(scene, camera)
        if tuple(state["world_matrix"]) in seen_cameras:
            raise ValueError(f"{name}: duplicate camera transform")
        seen_cameras.add(tuple(state["world_matrix"]))
        image_path = output / f"{name}.png"
        if receipt["views"][name] != {**state, "sha256": file_digest(image_path)}:
            raise ValueError(f"{name}: render receipt does not match the camera, frame, or image bytes")
        img = bpy.data.images.load(str(image_path), check_existing=False)
        try:
            width, height = state["resolution"]
            if tuple(img.size) != (width, height):
                raise ValueError(f"{name}: render dimensions differ")
            pixels = array("f", [0]) * len(img.pixels)
            img.pixels.foreach_get(pixels)
            pixel_digest = hashlib.sha256(pixels).hexdigest()
            if pixel_digest in seen_pixels:
                raise ValueError(f"{name}: duplicate rendered pixels")
            seen_pixels.add(pixel_digest)
            center = (height // 2 * width + width // 2) * 4
            edge = (45 * width + 45) * 4
            if sum(abs(a - b) for a, b in zip(pixels[center:center+3], pixels[edge:edge+3])) <= .04:
                raise ValueError(f"{name}: expected subject/background contrast not observed")
        finally:
            bpy.data.images.remove(img)
    print("Render check: distinct views and receipt match the saved .blend")


def check(output):
    assert bpy.ops.wm.open_mainfile(filepath=str(output / "lens.blend"), use_scripts=False) == {"FINISHED"}
    scene = bpy.context.scene
    assert scene.unit_settings.system == "METRIC" and scene.camera.name == "hero"
    parts = parts_snapshot(bpy.data.collections[ASSET].objects)
    assert (len(parts), len({part["material"] for part in parts.values()})) == (7, 5)
    diameter = max(part["bounds"][1] for part in parts.values()) - min(part["bounds"][0] for part in parts.values())
    height = max(part["bounds"][5] for part in parts.values()) - min(part["bounds"][4] for part in parts.values())
    assert abs(diameter - .074) < GEOMETRY_TOLERANCE and abs(height - .0785) < GEOMETRY_TOLERANCE
    check_renders(output, scene)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    assert bpy.ops.import_scene.gltf(filepath=str(output / "lens.glb")) == {"FINISHED"}
    compare_parts(parts, parts_snapshot(bpy.context.scene.objects))
    print("GLB reimport: named parts, material assignments, shader values, transforms and bounds match")


if __name__ == "__main__":
    action, folder = sys.argv[sys.argv.index("--") + 1:]
    {"build": build, "check": check}[action](Path(folder).resolve())
