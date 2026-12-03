"""Background-only Cycles bake and GLB fixture; no existing user scene is touched."""
import json
import math
from pathlib import Path
import struct
import sys

import bpy

SIZE = 128
PART = "Baked panel"


def plane_mesh(name, subdivisions, displacement=False):
    mesh = bpy.data.meshes.new(name)
    side = subdivisions + 1
    verts = []
    for y in range(side):
        for x in range(side):
            u, v = x / subdivisions, y / subdivisions
            z = .035 * math.sin(math.tau * 3 * u) * math.sin(math.tau * 2 * v) if displacement else 0
            verts.append((u - .5, v - .5, z))
    faces = [(y * side + x, y * side + x + 1, (y + 1) * side + x + 1, (y + 1) * side + x)
             for y in range(subdivisions) for x in range(subdivisions)]
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    uv = mesh.uv_layers.new(name="UVMap")
    for polygon in mesh.polygons:
        polygon.use_smooth = True
        for index in polygon.loop_indices:
            vertex = mesh.vertices[mesh.loops[index].vertex_index]
            uv.data[index].uv = (vertex.co.x + .5, vertex.co.y + .5)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def image_node(material, name):
    image = bpy.data.images.new(name, width=SIZE, height=SIZE, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.name = name
    node.image = image
    material.node_tree.nodes.active = node
    return node


def bake(target, source, node, mode, filename):
    tree = target.data.materials[0].node_tree
    for item in tree.nodes:
        item.select = False
    node.select = True
    tree.nodes.active = node
    bpy.ops.object.select_all(action="DESELECT")
    target.select_set(True)
    source.select_set(True)
    bpy.context.view_layer.objects.active = target
    if not bpy.ops.object.bake.poll():
        raise RuntimeError("Bake operator is unavailable in this background context")
    result = bpy.ops.object.bake(type=mode, use_selected_to_active=True, cage_extrusion=.15, margin=4)
    if result != {"FINISHED"}:
        raise RuntimeError(f"{mode} bake did not finish")
    node.image.filepath_raw = str(filename)
    node.image.file_format = "PNG"
    node.image.save()


def make(output):
    if not bpy.app.background or bpy.data.filepath:
        raise ValueError("Build requires an empty background startup file")
    output.mkdir()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    low = plane_mesh(PART, 1)
    high = plane_mesh("High-frequency source", 64, True)

    high_mat = bpy.data.materials.new("Source roughness")
    high_mat.use_nodes = True
    high.data.materials.append(high_mat)
    tree = high_mat.node_tree
    tree.nodes.clear()
    output_node = tree.nodes.new("ShaderNodeOutputMaterial")
    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.5
    noise.inputs["Detail"].default_value = 1
    emission = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(noise.outputs["Fac"], emission.inputs["Color"])
    tree.links.new(emission.outputs["Emission"], output_node.inputs["Surface"])

    low_mat = bpy.data.materials.new("Baked PBR")
    low_mat.use_nodes = True
    low.data.materials.append(low_mat)
    nodes, links = low_mat.node_tree.nodes, low_mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (.3, .18, .08, 1)
    normal = image_node(low_mat, "Baked normal")
    roughness = image_node(low_mat, "Baked roughness")
    bake(low, high, normal, "NORMAL", output / "normal.png")
    bake(low, high, roughness, "EMIT", output / "roughness.png")
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.uv_map = "UVMap"
    separate = nodes.new("ShaderNodeSeparateColor")
    links.new(normal.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    links.new(roughness.outputs["Color"], separate.inputs["Color"])
    links.new(separate.outputs["Green"], shader.inputs["Roughness"])

    scene.render.image_settings.file_format = "PNG"
    scene.render.engine = "CYCLES"
    for img in (normal.image, roughness.image):
        img.pack()
    bpy.ops.wm.save_as_mainfile(filepath=str(output / "bake-source.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    result = bpy.ops.export_scene.gltf(filepath=str(output / "panel.glb"), export_format="GLB", use_selection=True)
    if result != {"FINISHED"}:
        raise RuntimeError("GLB export did not finish")
    print("Baked tangent normal and roughness into", output)


def glb_doc(filename):
    data = filename.read_bytes()
    if len(data) < 20:
        raise ValueError("Invalid GLB")
    magic, version, total, length, kind = struct.unpack_from("<4sIII4s", data)
    if (magic, version, total, kind) != (b"glTF", 2, len(data), b"JSON") or 20 + length > len(data):
        raise ValueError("Invalid GLB header")
    return json.loads(data[20:20 + length])


def validate(output):
    doc = glb_doc(output / "panel.glb")
    mat = next(m for m in doc["materials"] if m["name"] == "Baked PBR")
    normal_index = mat["normalTexture"]["index"]
    packed_index = mat["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]
    if normal_index == packed_index:
        raise ValueError("Normal and metallic-roughness textures must be distinct")
    for index in (normal_index, packed_index):
        texture = doc["textures"][index]
        image = doc["images"][texture["source"]]
        if image["mimeType"] != "image/png" or "bufferView" not in image:
            raise ValueError("Expected an embedded PNG")
    if bpy.ops.wm.open_mainfile(filepath=str(output / "bake-source.blend"), use_scripts=False) != {"FINISHED"}:
        raise ValueError("Source reopen failed")
    for name in (PART, "High-frequency source"):
        obj = bpy.data.objects.get(name)
        if obj is None or obj.type != "MESH" or not obj.data.uv_layers:
            raise ValueError(f"Missing editable source geometry or UV: {name}")
    for name in ("Baked normal", "Baked roughness"):
        img = bpy.data.images.get(name)
        if img is None or not img.packed_file or tuple(img.size) != (SIZE, SIZE):
            raise ValueError(f"Missing packed editable bake: {name}")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    result = bpy.ops.import_scene.gltf(filepath=str(output / "panel.glb"))
    if result != {"FINISHED"}:
        raise ValueError("GLB import failed")
    obj = bpy.data.objects.get(PART)
    if obj is None or obj.type != "MESH" or not obj.data.uv_layers:
        raise ValueError("Missing mesh or UV map")
    mat = obj.data.materials[0]
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    def source(socket, expected, output_name):
        if len(socket.links) != 1 or socket.links[0].from_node.type != expected:
            raise ValueError(f"Unexpected {expected} link")
        link = socket.links[0]
        if link.from_socket.name != output_name:
            raise ValueError(f"Unexpected {expected} output")
        return link.from_node

    normal_map = source(shader.inputs["Normal"], "NORMAL_MAP", "Normal")
    normal_image = source(normal_map.inputs["Color"], "TEX_IMAGE", "Color").image
    separate = source(shader.inputs["Roughness"], "SEPARATE_COLOR", "Green")
    rough_image = source(separate.inputs["Color"], "TEX_IMAGE", "Color").image
    if normal_image is None or rough_image is None or normal_image == rough_image:
        raise ValueError("Distinct normal and roughness images required")
    for image in (normal_image, rough_image):
        if image.colorspace_settings.name != "Non-Color" or tuple(image.size) != (SIZE, SIZE):
            raise ValueError("Texture dimensions or non-color interpretation differ")
    # Reject flat bakes and swapped channel layouts, not a visual-fidelity verdict.
    for image, channels in ((normal_image, (0, 1)), (rough_image, (1,))):
        pixels = image.pixels
        offsets = [(y * SIZE + x) * 4 for y in (16, 32, 48, 64, 80, 96, 112)
                   for x in (16, 32, 48, 64, 80, 96, 112)]
        ranges = [max(pixels[offset + channel] for offset in offsets)
                  - min(pixels[offset + channel] for offset in offsets) for channel in range(3)]
        if any(ranges[channel] < .03 for channel in channels):
            raise ValueError(f"Baked image lacks meaningful variation: {image.name}")
    print("GLB embedded normal and roughness wiring, UV, and texture variation verified")


if __name__ == "__main__":
    action, folder = sys.argv[sys.argv.index("--") + 1:]
    {"build": make, "check": validate}[action](Path(folder).resolve())
