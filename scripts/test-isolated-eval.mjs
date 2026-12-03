import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import net from 'node:net';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { buildPacket } from './build-eval-packet.mjs';
import { assertSupportedPlatform, runIsolatedEval, sandboxProfile } from './run-isolated-eval.mjs';

assert.throws(() => assertSupportedPlatform('linux'), /unsupported platform/);
assert.doesNotThrow(() => assertSupportedPlatform('darwin'));
const profile = sandboxProfile({ packet: '/packet', output: '/output', adapter: '/adapter', runtime: '/node' });
assert.match(profile, /\(deny default\)/);
assert.doesNotMatch(profile, /allow network/);
assert.match(profile, /\(subpath "\/packet"\)/);
assert.match(profile, /\(allow file-write\* \(literal "\/dev\/null"\) \(subpath "\/output"\)\)/);

const root = fs.mkdtempSync(path.join(os.tmpdir(), 'isolated-eval-test-'));
try {
  const source = path.join(root, 'case');
  const packet = path.join(root, 'packet');
  fs.mkdirSync(source);
  fs.writeFileSync(path.join(source, 'input.json'), JSON.stringify({ id: 'fixture', request: 'Review this fixture.', artifacts: [] }));
  const criteria = path.join(source, 'criteria.md');
  const sibling = path.join(root, 'sibling.txt');
  fs.writeFileSync(criteria, 'private criteria');
  fs.writeFileSync(sibling, 'private sibling');
  buildPacket(source, packet, 'a'.repeat(40));
  const manifestSha256 = crypto.createHash('sha256').update(fs.readFileSync(path.join(packet, 'manifest.json'))).digest('hex');
  const adapter = fileURLToPath(new URL('./test-isolated-eval-child.mjs', import.meta.url));
  if (process.platform === 'darwin') {
    assert.throws(() => runIsolatedEval({ packet, manifestSha256: '0'.repeat(64), output: path.join(root, 'bad-hash'), adapter }), /mismatch/);
    assert.throws(() => runIsolatedEval({ packet, manifestSha256, output: packet, adapter }), /already exist/);
  } else {
    assert.throws(() => runIsolatedEval({ packet, manifestSha256, output: path.join(root, 'unsupported'), adapter }), /unsupported platform/);
  }
  if (process.argv.includes('--native')) {
    assert.equal(process.platform, 'darwin');
    const home = path.join(root, 'mock-home');
    fs.mkdirSync(home);
    const homeFile = path.join(home, 'sentinel.txt');
    fs.writeFileSync(homeFile, 'private mock home');
    const server = net.createServer();
    await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve));
    try {
      const output = path.join(root, 'result');
      const result = runIsolatedEval({ packet, manifestSha256, output, adapter, args: [sibling, criteria, homeFile, String(server.address().port)] });
      assert.equal(result.status, 'completed');
      assert.deepEqual(JSON.parse(fs.readFileSync(path.join(output, 'result.json'))), { packet: 'read', output: 'written', sibling: 'denied', criteria: 'denied', home: 'denied', inputWrite: 'denied', symlink: 'denied', childProcess: 'denied', network: 'denied' });
      console.log('Native sandbox boundary: passed');
    } finally { server.close(); }
  }
  console.log('Isolated evaluator unit checks: passed');
} finally { fs.rmSync(root, { recursive: true, force: true }); }
