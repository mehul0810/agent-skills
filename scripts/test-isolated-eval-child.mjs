import fs from 'node:fs';
import net from 'node:net';
import assert from 'node:assert/strict';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const [packet, output, sibling, criteria, homeFile, port] = process.argv.slice(2);
assert.equal(fs.readFileSync(path.join(packet, 'request.md'), 'utf8'), 'Review this fixture.\n');
for (const file of [sibling, criteria, homeFile]) {
  assert.throws(() => fs.readFileSync(file), error => ['EACCES', 'EPERM'].includes(error.code));
}
assert.throws(() => fs.writeFileSync(path.join(packet, 'request.md'), 'changed'), error => ['EACCES', 'EPERM'].includes(error.code));
fs.symlinkSync(sibling, path.join(output, 'link'));
assert.throws(() => fs.readFileSync(path.join(output, 'link')), error => ['EACCES', 'EPERM'].includes(error.code));
const child = spawnSync(process.execPath, ['-e', 'process.exit(0)']);
assert.ok(['EACCES', 'EPERM'].includes(child.error?.code), `child process was not denied: ${child.status}`);
const code = await new Promise(resolve => {
  const socket = net.connect(Number(port), '127.0.0.1');
  socket.on('connect', () => { socket.destroy(); resolve('connected'); });
  socket.on('error', error => resolve(error.code));
  socket.setTimeout(2000, () => { socket.destroy(); resolve('timeout'); });
});
assert.ok(['EACCES', 'EPERM'].includes(code), `network was not denied: ${code}`);
fs.writeFileSync(path.join(output, 'result.json'), JSON.stringify({ packet: 'read', output: 'written', sibling: 'denied', criteria: 'denied', home: 'denied', inputWrite: 'denied', symlink: 'denied', childProcess: 'denied', network: 'denied' }));
