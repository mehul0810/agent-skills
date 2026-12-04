"""Run the 52-frame proxy and deliberately broken contact scenes in background Blender."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from check_completion import artifact_digest, read_json


def proof_checkpoint(root, broken, broken_evidence, repair):
    """Exercise the portable CLI with real, separately reopened .blend files."""
    plan, receipt = root/'completion-plan.json', root/'completion-receipt.json'
    broken_sha = artifact_digest(broken)
    plan.write_text(json.dumps({
        'version': 1, 'goal': 'Editable contact-motion proxy',
        'baseline': 'Factory-startup, 52 evaluated frames', 'source_sha256': broken_sha,
        'reference': 'Synthetic fixture, not a photorealism target',
        'approach': 'Reject penetrations before delivery',
        'required': {'reopen': 'Reopen candidate', 'seat-clearance': 'Evaluate seat clearance'},
    }))
    # Freeze independently of both mutable JSON documents before repairing.
    _, expected_plan_sha = read_json(plan)

    def row(status, evidence, sha):
        return {'status': status, 'evidence': evidence, 'candidate_sha256': sha}

    record = {'version': 1, 'plan_sha256': expected_plan_sha, 'candidate_sha256': broken_sha,
              'state': 'checkpoint', 'next_action': 'Repair seat clearance and reopen.',
              'checks': {'reopen': row('pass', 'Fresh Blender loaded the scene', broken_sha),
                         'seat-clearance': row('fail', broken_evidence, broken_sha)}}

    def gate(asset, *, complete=False, expected=0, diagnostic=''):
        receipt.write_text(json.dumps(record))
        checker = Path(__file__).with_name('check_completion.py')
        cmd = [sys.executable, '-B', str(checker), '--plan', str(plan),
               '--receipt', str(receipt), '--source', str(broken), '--candidate', str(asset),
               '--expected-plan-sha256', expected_plan_sha]
        result = subprocess.run(cmd + (['--require-complete'] if complete else []),
                                capture_output=True, text=True, timeout=10, check=False)
        if result.returncode != expected or diagnostic not in (result.stdout + result.stderr):
            raise RuntimeError(f'Unexpected completion result: {result}')
        return result.stdout

    gate(broken, complete=True, expected=1, diagnostic='not complete: seat-clearance')
    restored = json.loads(gate(broken))
    if restored['remaining'] != ['seat-clearance'] or restored['next_action'] != record['next_action']:
        raise RuntimeError('Fresh process did not retain the checkpoint')
    passing = repair(broken)
    passing_sha = artifact_digest(passing)
    if broken_sha != artifact_digest(broken) or broken_sha == passing_sha:
        raise RuntimeError('Repair must produce a different candidate without changing the source')
    gate(passing, complete=True, expected=1, diagnostic='different candidate')
    record.update(state='complete', candidate_sha256=passing_sha, next_action=None)
    record['checks'] = {'reopen': row('pass', 'Fresh Blender loaded the passing scene', passing_sha),
                        'seat-clearance': row('pass', 'Fresh 52-frame evaluator returned CHARACTER_PROXY_RESULT', passing_sha)}
    gate(passing, complete=True)
    print('PASS native failed candidate stays open; fresh proof on repaired source closes it', flush=True)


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
            ('axial-miss', "o=bpy.data.objects['Finger contact proxy']; o.delta_location.z=1.0",
             'Finger proxy lost steering contact'),
            ('tilted-axial-miss', "w=bpy.data.objects['Steering wheel center']; w.delta_rotation_euler.x=.65; o=bpy.data.objects['Finger contact proxy']; o.delta_location.z=1.0",
             'Finger proxy lost steering contact'),
            ('displaced-rim', "o=bpy.data.objects['Wheel visual proxy']; o.delta_location.z=.2",
             'Finger proxy lost steering contact'),
            ('failed-release', "o=bpy.data.objects['Finger contact proxy']; bpy.context.scene.frame_set(52); o.location.x=.165; o.keyframe_insert(data_path='location',frame=52)",
             'Finger proxy did not release'),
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
            if name == 'penetration':
                def repair(source):
                    destination = root/'repaired'
                    destination.mkdir()
                    candidate = destination/'character-proxy.blend'
                    shutil.copy2(source, candidate)
                    expression = ("import bpy; o=bpy.data.objects['Proxy rig']; "
                                  "bpy.context.scene.frame_set(19); o.location.z=-.22; "
                                  "o.keyframe_insert(data_path='location',frame=19); "
                                  "bpy.context.preferences.filepaths.save_version=0; "
                                  f"bpy.ops.wm.save_as_mainfile(filepath={str(candidate)!r}); "
                                  f"out={str(destination)!r}; "
                                  "exec(\"for frame in (4, 19, 31, 44):\\n"
                                  " bpy.context.scene.frame_set(frame)\\n"
                                  " bpy.context.scene.render.filepath = out + '/frame-%02d.png' % frame\\n"
                                  " bpy.ops.render.render(write_still=True)\")")
                    run([str(candidate), '--python-expr', expression])
                    run(['--python', str(fixture), '--', 'check', str(destination)],
                        text='CHARACTER_PROXY_RESULT')
                    return candidate

                proof_checkpoint(root, blend, expected, repair)
        tilted = root/'tilted-wheel'
        shutil.copytree(asset, tilted)
        blend = tilted/'character-proxy.blend'
        expression = ("import bpy; o=bpy.data.objects['Steering wheel center']; "
                      "o.delta_rotation_euler.x=.65; bpy.context.preferences.filepaths.save_version=0; "
                      f"bpy.ops.wm.save_as_mainfile(filepath={str(blend)!r})")
        run([str(blend), '--python-expr', expression])
        run(['--python', str(fixture), '--', 'check', str(tilted)], text='CHARACTER_PROXY_RESULT')
        print('PASS tilted wheel keeps valid grip and release', flush=True)
        if 'not a photorealistic person' not in output or 'not cloth simulation' not in output:
            raise RuntimeError('Fixture result must report evidence limits')


if __name__ == '__main__':
    main()
