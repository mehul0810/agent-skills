"""Build isolated user paths for disposable Blender integration tests.

This limits inherited user configuration; it is not an OS or network sandbox.
"""
import os
from pathlib import Path


def blender_test_environment(root, inherited=None):
    root = Path(root).resolve(strict=True)
    if not root.is_dir():
        raise ValueError("Test root must be an existing directory")
    source = os.environ if inherited is None else inherited
    replaced = {"HOME", "USERPROFILE", "APPDATA", "LOCALAPPDATA", "HOMEDRIVE", "HOMEPATH",
                "TMPDIR", "TMP", "TEMP"}
    env = {key: value for key, value in source.items()
           if not key.upper().startswith(("BLENDER_", "PYTHON", "XDG_"))
           and key.upper() not in replaced}
    paths = {
        "HOME": "home", "USERPROFILE": "home", "APPDATA": "appdata/roaming",
        "LOCALAPPDATA": "appdata/local", "TMPDIR": "tmp", "TMP": "tmp", "TEMP": "tmp",
        "BLENDER_USER_RESOURCES": "blender/resources", "BLENDER_USER_CONFIG": "blender/config",
        "BLENDER_USER_SCRIPTS": "blender/scripts", "BLENDER_USER_DATAFILES": "blender/datafiles",
        "XDG_CACHE_HOME": "xdg/cache", "XDG_DATA_HOME": "xdg/data", "XDG_CONFIG_HOME": "xdg/config",
        "XDG_STATE_HOME": "xdg/state", "XDG_RUNTIME_DIR": "xdg/runtime",
    }
    for key, relative in paths.items():
        directory = root / relative
        if directory.resolve() != directory:
            raise ValueError(f"Redirected Blender test directory: {relative}")
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        env[key] = str(directory)
    if os.name != "nt":
        Path(env["XDG_RUNTIME_DIR"]).chmod(0o700)
    if os.name == "nt":
        env["HOMEDRIVE"], env["HOMEPATH"] = os.path.splitdrive(env["HOME"])
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    return env
