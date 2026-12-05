"""Bounded local-material edit. Run only in a background Blender with autoexec disabled."""
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import sys

import bpy

PREFIX = "SafeEdit | "
SCHEMA = 2


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def enforce_runtime():
    before_script_args = sys.argv[:sys.argv.index("--")] if "--" in sys.argv else sys.argv
    if not bpy.app.background or not ({"--disable-autoexec", "-Y"} & set(before_script_args)):
        raise ValueError("Requires background Blender and --disable-autoexec")


def source_path(value):
    path = Path(value)
    if not path.is_absolute() or path.is_symlink() or not path.is_file() or path.suffix.lower() != ".blend":
        raise ValueError("Source must be an absolute, regular, non-symlink .blend")
    return path.resolve(strict=True)


def images():
    result = {}
    for image in bpy.data.images:
        if image.source in {"TILED", "SEQUENCE", "MOVIE"}:
            raise ValueError(f"Image source type is unsupported: {image.name} ({image.source})")
        if image.source != "FILE":
            continue
        if image.library is not None:
            raise ValueError("Linked-library images are not supported")
        if image.packed_file:
            data = image.packed_file.data
            result[image.name] = {"packed": True, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
        else:
            path = Path(bpy.path.abspath(image.filepath)).resolve()
            if not path.is_file():
                raise ValueError(f"Missing external image: {image.name}")
            result[image.name] = {"packed": False, "sha256": digest(path), "path": str(path)}
    return result


def open_project(path):
    if bpy.ops.wm.open_mainfile(filepath=str(path), use_scripts=False) != {"FINISHED"}:
        raise ValueError("Could not open source project")
    if bpy.data.libraries:
        raise ValueError("Linked libraries are outside this bounded edit")
    return images()


def mesh_geometry_digest(mesh):
    """Hash original local coordinates and topology, not evaluated geometry."""
    fingerprint = hashlib.sha256()
    fingerprint.update(struct.pack("<III", len(mesh.vertices), len(mesh.edges), len(mesh.polygons)))
    for vertex in mesh.vertices:
        fingerprint.update(struct.pack("<3f", *vertex.co))
    for edge in mesh.edges:
        fingerprint.update(struct.pack("<2I", *edge.vertices))
    for polygon in mesh.polygons:
        fingerprint.update(struct.pack("<I", len(polygon.vertices)))
        for vertex in polygon.vertices:
            fingerprint.update(struct.pack("<I", vertex))
    return fingerprint.hexdigest()


def snapshot():
    def roughness(slot):
        mat = slot.material
        if not mat or not mat.node_tree:
            return None
        nodes = [node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED"]
        if len(nodes) != 1:
            return None
        return float(nodes[0].inputs["Roughness"].default_value)

    geometry = {mesh.name: mesh_geometry_digest(mesh)
                for mesh in {obj.data for obj in bpy.data.objects if obj.type == "MESH"}}
    return {
        "scenes": sorted((scene.name, sorted(obj.name for obj in scene.objects),
                          scene.camera.name if scene.camera else None) for scene in bpy.data.scenes),
        "objects": {obj.name: {"type": obj.type, "data": obj.data.name if obj.data else None,
                               "mesh_geometry_sha256": geometry[obj.data.name] if obj.type == "MESH" else None,
                               "materials": [slot.material.name if slot.material else None for slot in obj.material_slots],
                               "roughness": [roughness(slot) for slot in obj.material_slots]}
                    for obj in bpy.data.objects},
        "images": images(),
    }


def selected(object_name, slot_index):
    obj = bpy.data.objects.get(object_name)
    if obj is None or obj.type != "MESH" or obj.library or obj.data.library or obj.override_library:
        raise ValueError("Target must be a local, non-overridden mesh object")
    if not 0 <= slot_index < len(obj.material_slots):
        raise ValueError("Material slot index out of bounds")
    slot = obj.material_slots[slot_index]
    if slot.link != "DATA":
        raise ValueError("Object-linked material slots are unsupported")
    mat = slot.material
    if mat is None or mat.library or mat.override_library or not mat.node_tree:
        raise ValueError("Target must have a local node material")
    surfaces = [node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED"]
    if len(surfaces) != 1:
        raise ValueError("Target must have exactly one Principled node")
    socket = surfaces[0].inputs["Roughness"]
    anim = mat.node_tree.animation_data
    if socket.is_linked or (anim and (anim.action or anim.drivers or anim.nla_tracks)):
        raise ValueError("Linked or animated roughness is unsupported")
    return obj, mat, socket


def inspect(path, name, slot):
    before = digest(path)
    open_project(path)
    obj, material, roughness = selected(name, slot)
    report = {"schema": SCHEMA, "source_sha256": before, "blender_version": bpy.app.version_string,
              "target": {"object": obj.name, "mesh": obj.data.name, "slot": slot,
                         "material": material.name, "roughness": roughness.default_value},
              "inventory": snapshot()}
    if digest(path) != before:
        raise ValueError("Source changed during inspection")
    return report


def edit(source, output, name, slot, value, expected_sha256):
    if not math.isfinite(value) or not 0 <= value <= 1:
        raise ValueError("Roughness must be between 0 and 1")
    if not re.fullmatch(r"[a-f0-9]{64}", expected_sha256):
        raise ValueError("Expected source SHA-256 must be 64 lowercase hexadecimal characters")
    if not output.is_absolute() or output.exists() or output.is_symlink():
        raise ValueError("Output must be a new absolute directory")
    output = output.parent.resolve(strict=True) / output.name
    # Preflight before any output directory or file is created.
    plan = inspect(source, name, slot)
    if plan["source_sha256"] != expected_sha256:
        raise ValueError("Source does not match the inspected SHA-256")
    obj, mat, _ = selected(name, slot)
    if any(x.name.startswith(PREFIX) for x in bpy.data.materials) or any(x.name.startswith(PREFIX) for x in bpy.data.meshes):
        raise ValueError("Project already contains this edit's reserved names")
    mesh_copy = obj.data.copy()
    mesh_copy.name = PREFIX + obj.data.name
    material_copy = mat.copy()
    material_copy.name = PREFIX + mat.name
    obj.data = mesh_copy
    obj.data.materials[slot] = material_copy
    selected(name, slot)[2].default_value = value
    if digest(source) != plan["source_sha256"]:
        raise ValueError("Source changed before save")
    output.mkdir(mode=0o700)
    out = output / "edited.blend"
    bpy.context.preferences.filepaths.save_version = 0
    if bpy.ops.wm.save_as_mainfile(filepath=str(out), check_existing=False, relative_remap=True) != {"FINISHED"}:
        raise ValueError("Could not save edited project")
    if digest(source) != plan["source_sha256"]:
        raise ValueError("Source changed during save; output is not verified")
    plan["requested_roughness"] = value
    plan["edited_sha256"] = digest(out)
    (output / "edit-plan.json").write_text(json.dumps(plan, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(json.dumps({"status": "saved-unverified", "output": str(out), "source_sha256": plan["source_sha256"]}))


def verify(source, output):
    if (output / "edit-plan.json").is_symlink() or (output / "edited.blend").is_symlink():
        raise ValueError("Output files must not be symlinks")
    manifest = json.loads((output / "edit-plan.json").read_text(encoding="utf-8"))
    if manifest.get("schema") != SCHEMA:
        raise ValueError("Unsupported edit-plan schema; rerun inspection and edit from the original")
    edited = output / "edited.blend"
    if digest(source) != manifest["source_sha256"] or digest(edited) != manifest["edited_sha256"]:
        raise ValueError("Source or output changed since edit")
    source_report = inspect(source, manifest["target"]["object"], manifest["target"]["slot"])
    source_report = json.loads(json.dumps(source_report))
    if source_report != {k: manifest[k] for k in ("schema", "source_sha256", "blender_version", "target", "inventory")}:
        raise ValueError("Original project differs from edit plan")
    open_project(edited)
    actual = snapshot()
    expected = source_report["inventory"]
    # JSON round-trip normalizes tuples to lists for exact structure comparisons.
    expected = json.loads(json.dumps(expected))
    target = manifest["target"]
    expected["objects"][target["object"]]["data"] = PREFIX + target["mesh"]
    for name, obj in actual["objects"].items():
        if name in expected["objects"] and obj["mesh_geometry_sha256"] != expected["objects"][name]["mesh_geometry_sha256"]:
            raise ValueError(f"Base mesh coordinates or topology changed unexpectedly: {name}")
    expected["objects"][target["object"]]["materials"][target["slot"]] = PREFIX + target["material"]
    expected["objects"][target["object"]]["roughness"][target["slot"]] = float(
        # Blender persists node socket values in single precision.
        selected(target["object"], target["slot"])[2].default_value)
    if actual != expected:
        # Normalize scene tuples in the same way as persisted JSON.
        if json.loads(json.dumps(actual)) != expected:
            raise ValueError("Scene, object, material assignment, or image inventory changed unexpectedly")
    _, mat, socket = selected(target["object"], target["slot"])
    if mat.name != PREFIX + target["material"] or not math.isclose(socket.default_value, manifest["requested_roughness"], abs_tol=1e-6):
        raise ValueError("Edited material or requested value did not persist")
    print(json.dumps({"status": "verified", "source_sha256": manifest["source_sha256"],
                      "edited_sha256": manifest["edited_sha256"], "scope": "inventory, base mesh geometry and selected material only"}))


def main():
    enforce_runtime()
    args = sys.argv[sys.argv.index("--") + 1:]
    if len(args) == 4 and args[0] == "inspect":
        print(json.dumps(inspect(source_path(args[1]), args[2], int(args[3])), sort_keys=True))
    elif len(args) == 7 and args[0] == "edit":
        edit(source_path(args[1]), Path(args[2]), args[3], int(args[4]), float(args[5]), args[6])
    elif len(args) == 3 and args[0] == "verify":
        output = Path(args[2])
        if not output.is_absolute() or output.is_symlink() or not output.is_dir():
            raise ValueError("Output must be a regular absolute directory")
        verify(source_path(args[1]), output.resolve(strict=True))
    else:
        raise ValueError("Usage: inspect SOURCE OBJECT SLOT | edit SOURCE NEW_DIR OBJECT SLOT ROUGHNESS EXPECTED_SHA256 | verify SOURCE DIR")


if __name__ == "__main__":
    main()
