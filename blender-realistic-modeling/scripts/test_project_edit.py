"""Exercise project_edit with a synthetic project in a disposable directory."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from blender_test_environment import blender_test_environment

SCRIPT = Path(__file__).with_name("project_edit.py").resolve()
FIXTURE = '''
import bpy, sys
from pathlib import Path
import shutil
root = Path(sys.argv[sys.argv.index("--") + 1])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
mat = bpy.data.materials.new("Original")
mat.use_nodes = True
mat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = .25
mesh = bpy.data.meshes.new("Shared mesh")
mesh.from_pydata([(0,0,0),(1,0,0),(0,1,0)], [], [(0,1,2)])
mesh.materials.append(mat)
for name in ["Target", "Neighbor"]:
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
second = bpy.data.scenes.new("Additional scene")
second.collection.objects.link(bpy.data.objects["Neighbor"])
img = bpy.data.images.new("Packed skin map", width=2, height=2)
img.generated_color = (.2,.4,.6,1)
img.filepath_raw = str(root / "packed.png")
img.file_format = "PNG"
img.save()
img.pack()
texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
texture.image = img
external = bpy.data.images.load(str(root / "external.png"))
external.name = "External"
external.use_fake_user = True
external.filepath = "//external.png"
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(root / "source.blend"))
'''
PNG_HEX = ("89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
           "0000000d49444154789c63606060f80f0001040100bb86d9430000000049454e44ae426082")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--blender", required=True, type=Path)
    blender = parser.parse_args().blender.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="blender-project-edit-") as temp:
        root = Path(temp)
        (root / "external.png").write_bytes(bytes.fromhex(PNG_HEX))
        setup = root / "setup.py"
        setup.write_text(FIXTURE, encoding="utf-8")
        env = blender_test_environment(root)
        prefix = [str(blender), "--background", "--factory-startup", "--disable-autoexec", "--python-exit-code", "19"]

        def run(script, *args, error=None):
            result = subprocess.run([*prefix, "--python", str(script), "--", *map(str, args)], env=env,
                                    text=True, capture_output=True, timeout=120, check=False)
            if result.returncode != (19 if error else 0) or (error and error not in result.stdout + result.stderr):
                raise RuntimeError(f"Unexpected exit {result.returncode}:\n{result.stdout}\n{result.stderr}")
            print("PASS", args[0], error or "", flush=True)
            return result.stdout

        run(setup, root)
        source = root / "source.blend"
        old_hash = hashlib.sha256(source.read_bytes()).hexdigest()
        output = root / "result"
        report = run(SCRIPT, "inspect", source, "Target", "0")
        assert '"Packed skin map"' in report and '"Neighbor"' in report
        no_guard = subprocess.run([str(blender), "--background", "--factory-startup", "--python-exit-code", "19",
                                   "--python", str(SCRIPT), "--", "inspect", str(source), "-Y", "0"],
                                  env=env, text=True, capture_output=True, timeout=120, check=False)
        assert no_guard.returncode == 19 and "Requires background Blender and --disable-autoexec" in (
            no_guard.stdout + no_guard.stderr)
        print("PASS target name cannot satisfy autoexec guard", flush=True)
        stale = root / "stale"
        run(SCRIPT, "edit", source, stale, "Target", "0", ".7", "0" * 64,
            error="Source does not match the inspected SHA-256")
        assert not stale.exists()
        run(SCRIPT, "edit", source, output, "Target", "0", ".7", old_hash)
        assert hashlib.sha256(source.read_bytes()).hexdigest() == old_hash
        first = (output / "edited.blend").read_bytes()
        run(SCRIPT, "verify", source, output)
        # Same names, counts, dimensions, materials and new roughness; only
        # one authored coordinate changed. Give the candidate its real SHA-256.
        substituted = root / "substituted"
        shutil.copytree(output, substituted)
        substitute = substituted / "edited.blend"
        change = root / "change-geometry.py"
        change.write_text("""
import bpy, sys
path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.open_mainfile(filepath=path, use_scripts=False)
bpy.data.objects["Target"].data.vertices[0].co.x = 0.125
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=path)
""", encoding="utf-8")
        run(change, substitute)
        plan_path = substituted / "edit-plan.json"
        manifest = json.loads(plan_path.read_text(encoding="utf-8"))
        manifest["edited_sha256"] = hashlib.sha256(substitute.read_bytes()).hexdigest()
        plan_path.write_text(json.dumps(manifest), encoding="utf-8")
        run(SCRIPT, "verify", source, substituted,
            error="Base mesh coordinates or topology changed unexpectedly: Target")
        assert (output / "edited.blend").read_bytes() == first
        run(SCRIPT, "edit", source, output, "Target", "0", ".7", old_hash,
            error="Output must be a new absolute directory")
        assert (output / "edited.blend").read_bytes() == first
        run(SCRIPT, "edit", source, root / "invalid", "Target", "9", ".7", old_hash,
            error="Material slot index out of bounds")
        assert not (root / "invalid").exists()
        linked_script = root / "linked.py"
        linked_script.write_text('''
import bpy, sys
bpy.ops.wm.open_mainfile(filepath=sys.argv[sys.argv.index("--")+1], use_scripts=False)
tree = bpy.data.materials["Original"].node_tree
rgb = tree.nodes.new("ShaderNodeValue")
tree.links.new(rgb.outputs[0], tree.nodes.get("Principled BSDF").inputs["Roughness"])
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[sys.argv.index("--")+2])
''', encoding="utf-8")
        linked = root / "linked.blend"
        run(linked_script, source, linked)
        linked_hash = hashlib.sha256(linked.read_bytes()).hexdigest()
        run(SCRIPT, "edit", linked, root / "linked-result", "Target", "0", ".7", linked_hash,
            error="Linked or animated roughness is unsupported")
        assert not (root / "linked-result").exists()
        (root / "external.png").unlink()
        missing = root / "missing"
        run(SCRIPT, "edit", source, missing, "Target", "0", ".7", old_hash, error="Missing external image")
        assert not missing.exists()
        run(SCRIPT, "verify", source, output, error="Missing external image")
        assert hashlib.sha256(source.read_bytes()).hexdigest() == old_hash


if __name__ == "__main__":
    main()
