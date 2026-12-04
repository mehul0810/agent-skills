"""Pure tests, plus an opt-in native smoke check via --blender PATH."""
import argparse
import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from blender_test_environment import blender_test_environment


SMOKE = r'''
import bpy, json, os, sys, tempfile
addons = {}
for addon in bpy.context.preferences.addons:
    module = sys.modules.get(addon.module)
    addons[addon.module] = getattr(module, "__file__", None)
print("BLENDER_ENV_SMOKE=" + json.dumps({
    "version": bpy.app.version_string,
    "background": bpy.app.background,
    "online": bpy.app.online_access,
    "autoexec_disabled": not bpy.context.preferences.filepaths.use_scripts_auto_execute,
    "system": bpy.utils.resource_path("SYSTEM"),
    "local": bpy.utils.resource_path("LOCAL"),
    "paths": {"user": bpy.utils.resource_path("USER"),
              "config": bpy.utils.user_resource("CONFIG"),
              "home": os.environ.get("HOME"),
              "cache": os.environ.get("XDG_CACHE_HOME"),
              "temp": tempfile.gettempdir()},
    "addons": addons,
}))
'''


def native_smoke(blender):
    with tempfile.TemporaryDirectory(prefix="blender-env-smoke-") as work:
        root = Path(work).resolve()
        bogus = str(root / "inherited-user-must-not-be-used")
        inherited = dict(os.environ, HOME=bogus, BLENDER_USER_RESOURCES=bogus,
                         BLENDER_USER_CONFIG=bogus, BLENDER_SYSTEM_SCRIPTS=bogus,
                         PYTHONPATH=bogus, PYTHONHOME=bogus, XDG_CACHE_HOME=bogus,
                         TMPDIR=bogus, TMP=bogus, TEMP=bogus)
        env = blender_test_environment(root, inherited)
        binary = str(Path(blender).resolve(strict=True))
        help_result = subprocess.run([binary, "--background", "--factory-startup", "--disable-autoexec", "--help"],
                                     env=env, capture_output=True, text=True,
                                     timeout=120, check=False)
        if help_result.returncode or "--offline-mode" not in help_result.stdout:
            raise RuntimeError("Native smoke unverified: Blender does not advertise --offline-mode")
        command = [binary, "--background", "--factory-startup",
                   "--offline-mode", "--disable-autoexec", "--python-exit-code", "17",
                   "--python-expr", SMOKE]
        result = subprocess.run(command, env=env, capture_output=True, text=True, timeout=120, check=False)
        output = result.stdout + result.stderr
        if result.returncode or any(message in output.lower() for message in (
                "traceback (most recent call last)", "permission denied", "operation not permitted")):
            raise RuntimeError(f"Native smoke failed (offline mode may be unsupported):\n{output}")
        marker = "BLENDER_ENV_SMOKE="
        rows = [line[len(marker):] for line in result.stdout.splitlines() if line.startswith(marker)]
        if len(rows) != 1:
            raise RuntimeError(f"Native smoke result missing or ambiguous; offline mode may be unsupported:\n{output}")
        data = json.loads(rows[0])
        if not data["background"] or data["online"] or not data["autoexec_disabled"]:
            raise RuntimeError("Native smoke did not observe background, offline and autoexec-disabled settings")
        expected = {"user": env["BLENDER_USER_RESOURCES"], "config": env["BLENDER_USER_CONFIG"],
                    "home": env["HOME"], "cache": env["XDG_CACHE_HOME"], "temp": env["TMPDIR"]}
        for name, value in data["paths"].items():
            if not value or Path(value).resolve() != Path(expected[name]).resolve():
                raise RuntimeError(f"Effective {name} path is not the isolated path: {value!r}")
        if Path(bogus).exists():
            raise RuntimeError("Blender used the inherited user directory")
        # LOCAL is the installation's bundled resources; SYSTEM may instead be a
        # separate, nonexistent machine-wide configuration directory on macOS.
        local = Path(data["local"]).resolve(strict=True)
        for name, origin in data["addons"].items():
            if not origin or not Path(origin).resolve(strict=True).is_relative_to(local):
                raise RuntimeError(f"Add-on origin is not established inside Blender system resources: {name}: {origin!r}")
        origins = (f"{len(data['addons'])} enabled add-on origins inside {local}"
                   if data["addons"] else "no enabled add-ons; origins not applicable")
        print(f"PASS native Blender {data['version']}: isolated user paths; {origins}", flush=True)


class BlenderTestEnvironmentTest(unittest.TestCase):
    def test_inherited_overrides_are_removed_and_paths_exist(self):
        inherited = {"HOME": "/user", "BLENDER_USER_CONFIG": "/user/config",
                     "blender_system_scripts": "/user/scripts", "PYTHONPATH": "/user/code",
                     "PYTHONHOME": "/user/python", "PYTHONUSERBASE": "/user/base",
                     "XDG_DATA_DIRS": "/user/data", "APPDATA": "/user/appdata",
                     "TMPDIR": "/user/tmp", "PATH": "/bin", "SystemRoot": "C:/Windows",
                     "DISPLAY": ":0"}
        with tempfile.TemporaryDirectory() as work:
            root = Path(work).resolve()
            env = blender_test_environment(root, inherited)
            self.assertEqual(inherited["HOME"], "/user")
            for key in ("blender_system_scripts", "PYTHONPATH", "PYTHONHOME", "PYTHONUSERBASE", "XDG_DATA_DIRS"):
                self.assertNotIn(key, env)
            for key in ("HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "TMPDIR", "TMP", "TEMP",
                        "BLENDER_USER_RESOURCES", "BLENDER_USER_CONFIG", "BLENDER_USER_SCRIPTS",
                        "BLENDER_USER_DATAFILES", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME",
                        "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
                path = Path(env[key])
                self.assertTrue(path.is_dir(), key)
                self.assertTrue(path.is_relative_to(root), key)
            self.assertEqual(env["PYTHONDONTWRITEBYTECODE"], "1")
            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(Path(env["XDG_RUNTIME_DIR"]).stat().st_mode), 0o700)
            for key in ("PATH", "SystemRoot", "DISPLAY"):
                self.assertEqual(env[key], inherited[key])

    def test_redirected_parent_cannot_create_external_paths(self):
        with tempfile.TemporaryDirectory() as work, tempfile.TemporaryDirectory() as outside:
            root = Path(work)
            (root / "xdg").symlink_to(outside, target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "Redirected"):
                blender_test_environment(root, {})
            self.assertEqual(list(Path(outside).iterdir()), [])

    def test_requires_existing_directory(self):
        with tempfile.TemporaryDirectory() as work:
            with self.assertRaises(FileNotFoundError):
                blender_test_environment(Path(work) / "missing", {})
            file = Path(work) / "file"
            file.touch()
            with self.assertRaises(ValueError):
                blender_test_environment(file, {})


if __name__ == "__main__":
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--blender")
    args, remaining = parser.parse_known_args()
    tests = unittest.main(argv=[sys.argv[0], *remaining], exit=False)
    if not tests.result.wasSuccessful():
        sys.exit(1)
    if args.blender:
        native_smoke(args.blender)
