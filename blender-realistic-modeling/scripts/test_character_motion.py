"""Run the 52-frame proxy and deliberately broken contact scenes in background Blender."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--blender', type=Path, required=True)
    blender = parser.parse_args().blender.resolve(strict=True)
    fixture = Path(__file__).with_name('character_motion_fixture.py').resolve()
    with tempfile.TemporaryDirectory(prefix='blender-character-proxy-') as directory:
        root = Path(directory)
        env = {**os.environ, 'BLENDER_USER_RESOURCES': str(root/'user'), 'PYTHONDONTWRITEBYTECODE': '1'}
        base = [str(blender), '--background', '--factory-startup', '--disable-autoexec', '--python-exit-code', '17']

        def run(args, expected=0, text=None):
            result = subprocess.run([*base, *args], env=env, capture_output=True, text=True, timeout=180, check=False)
            output = result.stdout + result.stderr
            if result.returncode != expected or (text and text not in output):
                raise RuntimeError(f'Unexpected Blender result {result.returncode}; wanted {expected} / {text}\n{output}')
            return output

        asset = root/'positive'
        run(['--python', str(fixture), '--', 'build', str(asset)])
        output = run(['--python', str(fixture), '--', 'check', str(asset)], text='CHARACTER_PROXY_RESULT')
        print('PASS clean build and 52 sequential evaluated frames', flush=True)
        cases = [
            ('penetration', "o=bpy.data.objects['Proxy rig']; bpy.context.scene.frame_set(19); o.location.z=-.26; o.keyframe_insert(data_path='location',frame=19)",
             'Seat penetration'),
            ('missed-grip', "o=bpy.data.objects['Finger contact proxy']; bpy.context.scene.frame_set(44); o.location.x=.205; o.keyframe_insert(data_path='location',frame=44)",
             'Finger proxy lost steering contact'),
            ('flat-garment', "keys=bpy.data.objects['Separate garment proxy'].data.shape_keys; [setattr(v,'co',keys.key_blocks['Basis'].data[i].co) for i,v in enumerate(keys.key_blocks['Drape'].data)]",
             'Evaluated garment proxy did not change shape'),
        ]
        for name, edit, expected in cases:
            destination = root/name
            shutil.copytree(asset, destination)
            blend = destination/'character-proxy.blend'
            expression = f'import bpy; {edit}; bpy.context.preferences.filepaths.save_version=0; bpy.ops.wm.save_as_mainfile(filepath={str(blend)!r})'
            run([str(blend), '--python-expr', expression])
            run(['--python', str(fixture), '--', 'check', str(destination)], expected=17, text=expected)
            print('PASS scene mutation rejected:', name, flush=True)
        if 'not a photorealistic person' not in output or 'not cloth simulation' not in output:
            raise RuntimeError('Fixture result must report evidence limits')


if __name__ == '__main__':
    main()
