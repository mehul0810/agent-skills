"""Opt-in Blender integration tests. Only task-owned fixture copies are edited."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import zlib

from blender_test_environment import blender_test_environment


def edit_glb(path, edit):
    # The fixed fixture is a GLB 2.0 package with JSON followed by one binary chunk.
    blob = path.read_bytes()
    magic, version, size, json_size, kind = struct.unpack_from("<4sIII4s", blob)
    if (magic, version, size, kind) != (b"glTF", 2, len(blob), b"JSON"):
        raise ValueError("Unexpected fixture GLB header")
    end = 20 + json_size
    model = json.loads(blob[20:end])
    binary = bytearray(blob[end:])
    edit(model, binary)
    payload = json.dumps(model, separators=(",", ":")).encode("utf-8")
    payload += b" " * (-len(payload) % 4)
    header = struct.pack("<4sIII4s", magic, version, 20 + len(payload) + len(binary), len(payload), kind)
    path.write_bytes(header + payload + binary)


def node_named(model, name):
    return next(node for node in model["nodes"] if node["name"] == name)


def primitive(model, name):
    return model["meshes"][node_named(model, name)["mesh"]]["primitives"][0]


def swap_materials(path):
    def edit(model, _):
        barrel, accent = (primitive(model, name) for name in ("Barrel shell", "Accent ring"))
        barrel["material"], accent["material"] = accent["material"], barrel["material"]
    edit_glb(path / "lens.glb", edit)


def change_roughness(path):
    def edit(model, _):
        material = model["materials"][primitive(model, "Accent ring")["material"]]
        material["pbrMetallicRoughness"]["roughnessFactor"] = .9
    edit_glb(path / "lens.glb", edit)


def move_part(path):
    edit_glb(path / "lens.glb", lambda model, _: node_named(model, "Accent ring").update(
        translation=[.002, 0, 0]))


def shift_vertices(path):
    def edit(model, binary):
        accessor = model["accessors"][primitive(model, "Accent ring")["attributes"]["POSITION"]]
        view = model["bufferViews"][accessor["bufferView"]]
        if (view["buffer"], accessor["type"], accessor["componentType"]) != (0, "VEC3", 5126):
            raise ValueError("Expected fixture float position buffer")
        # Translate vertices, not the object's transform, to exercise part bounds.
        start = 8 + view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        stride = view.get("byteStride", 12)
        for i in range(accessor["count"]):
            offset = start + i * stride
            x = struct.unpack_from("<f", binary, offset)[0]
            struct.pack_into("<f", binary, offset, x + .002)
        for key in ("min", "max"):
            accessor[key][0] += .002
    edit_glb(path / "lens.glb", edit)


def edit_receipt(path, edit):
    filename = path / "renders.json"
    receipt = json.loads(filename.read_text(encoding="utf-8"))
    edit(receipt)
    filename.write_text(json.dumps(receipt), encoding="utf-8")


def replace_profile(path, *, update_hash=False):
    profile = path / "profile.png"
    shutil.copyfile(path / "hero.png", profile)
    if update_hash:
        # Change PNG bytes without changing the decoded image.
        original = profile.read_bytes()
        iend = original[-12:]
        if iend[4:8] != b"IEND":
            raise ValueError("Expected fixture PNG terminator")
        chunk = b"tEXtComment\0Duplicate with new bytes"
        altered = original[:-12] + struct.pack(">I", len(chunk) - 4) + chunk + struct.pack(">I", zlib.crc32(chunk)) + iend
        profile.write_bytes(altered)
        digest = hashlib.sha256(altered).hexdigest()
        edit_receipt(path, lambda receipt: receipt["views"]["profile"].update(sha256=digest))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", required=True, type=Path)
    args = parser.parse_args()
    fixture = Path(__file__).with_name("lens_fixture.py").resolve()
    with tempfile.TemporaryDirectory(prefix="blender-lens-test-") as work:
        root = Path(work)
        positive = root / "positive"
        env = blender_test_environment(root)
        command = [str(args.blender.resolve(strict=True)), "--background", "--factory-startup", "--disable-autoexec",
                   "--python-exit-code", "17", "--python", str(fixture), "--"]

        def run(action, path, error=None):
            result = subprocess.run([*command, action, str(path)], env=env, capture_output=True,
                                    text=True, timeout=180, check=False)
            log = result.stdout + result.stderr
            if result.returncode != (17 if error else 0) or (error and error not in log):
                raise RuntimeError(f"{action} {path.name}: unexpected result ({result.returncode})\n{log}")
            print(f"PASS {action} {path.name}", flush=True)

        run("build", positive)
        run("check", positive)
        cases = [
            ("swapped-material-assignment", swap_materials, "material assignment changed"),
            ("changed-roughness", change_roughness, "shader differs"),
            ("moved-part", move_part, "transform differs"),
            ("shifted-part-vertices", shift_vertices, "bounds differs"),
            ("replaced-still", replace_profile, "render receipt does not match"),
            ("duplicate-even-with-matching-hash", lambda folder: replace_profile(folder, update_hash=True),
             "duplicate rendered pixels"),
            ("wrong-camera-frame", lambda folder: edit_receipt(
                folder, lambda receipt: receipt["views"]["profile"].update(frame=999)),
             "render receipt does not match"),
            ("wrong-source", lambda folder: edit_receipt(
                folder, lambda receipt: receipt.update(source_sha256="0" * 64)),
             "Render receipt does not match the saved .blend"),
        ]
        for name, change, error in cases:
            case = root / name
            shutil.copytree(positive, case)
            change(case)
            run("check", case, error)


if __name__ == "__main__":
    main()
