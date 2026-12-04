"""Opt-in real Blender bake/reimport regression; edits only disposable test data."""
import argparse
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

from blender_test_environment import blender_test_environment

SCRIPT = Path(__file__).with_name("textured_bake_fixture.py").resolve()


def mutate_glb(path, mode):
    data = path.read_bytes()
    magic, version, total, size, kind = struct.unpack_from("<4sIII4s", data)
    if (magic, version, total, kind) != (b"glTF", 2, len(data), b"JSON"):
        raise ValueError("Invalid fixture GLB")
    end = 20 + size
    model = json.loads(data[20:end])
    material = next(item for item in model["materials"] if item["name"] == "Baked PBR")
    pbr = material["pbrMetallicRoughness"]
    if mode == "missing-normal":
        del material["normalTexture"]
    elif mode == "missing-roughness":
        del pbr["metallicRoughnessTexture"]
    elif mode == "swapped-textures":
        normal = material["normalTexture"]
        roughness = pbr["metallicRoughnessTexture"]
        normal["index"], roughness["index"] = roughness["index"], normal["index"]
    else:
        raise ValueError(f"Unknown mutation {mode}")
    encoded = json.dumps(model, separators=(",", ":")).encode("utf-8")
    encoded += b" " * (-len(encoded) % 4)
    tail = data[end:]
    header = struct.pack("<4sIII4s", magic, version, 20 + len(encoded) + len(tail), len(encoded), kind)
    path.write_bytes(header + encoded + tail)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", type=Path, required=True)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="blender-bake-test-") as work:
        root = Path(work)
        original = root / "positive"
        env = blender_test_environment(root)
        command = [str(args.blender.resolve(strict=True)), "--background", "--factory-startup",
                   "--disable-autoexec", "--python-exit-code", "17", "--python", str(SCRIPT), "--"]

        def run(action, directory, expected_error=None):
            result = subprocess.run([*command, action, str(directory)], env=env, text=True,
                                    capture_output=True, timeout=180, check=False)
            if result.returncode != (17 if expected_error else 0):
                raise RuntimeError(f"{action} {directory.name}: status {result.returncode}\n{result.stdout}\n{result.stderr}")
            if expected_error and expected_error not in result.stdout + result.stderr:
                raise RuntimeError(f"{directory.name}: failed for a different reason\n{result.stdout}\n{result.stderr}")
            print(f"PASS {action} {directory.name}", flush=True)

        run("build", original)
        run("check", original)
        for mode, error in (("missing-normal", "normalTexture"), ("missing-roughness", "metallicRoughnessTexture"),
                            ("swapped-textures", "Baked image lacks meaningful variation")):
            variant = root / mode
            shutil.copytree(original, variant)
            mutate_glb(variant / "panel.glb", mode)
            run("check", variant, error)


if __name__ == "__main__":
    main()
