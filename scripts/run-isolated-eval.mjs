#!/usr/bin/env node
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { verifyPacket } from './build-eval-packet.mjs';
import { listRegularFiles, safeReadFile } from './bounded-files.mjs';

const hash = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const quoted = value => JSON.stringify(value);

export function assertSupportedPlatform(platform) {
  if (platform !== 'darwin') throw new Error('Isolated evaluator requires macOS sandbox-exec; unsupported platform');
}

export function sandboxProfile({ packet, output, adapter, runtime }) {
  const ancestors = new Set();
  for (const file of [packet, output, adapter, runtime]) {
    for (let dir = path.dirname(file); dir !== '/'; dir = path.dirname(dir)) ancestors.add(dir);
  }
  const metadata = [...ancestors].map(dir => `(literal ${quoted(dir)})`).join(' ');
  return `(version 1)
(deny default)
(allow process-exec (literal ${quoted(runtime)}))
(allow sysctl-read)
(allow file-read-metadata ${metadata})
(allow file-read* (literal "/") (subpath "/System/Library") (subpath "/usr/lib") (literal "/dev/null") (literal "/dev/random") (literal "/dev/urandom") (literal ${quoted(runtime)}) (literal ${quoted(adapter)}) (subpath ${quoted(packet)}) (subpath ${quoted(output)}))
(allow file-write* (literal "/dev/null") (subpath ${quoted(output)}))
`;
}

export function runIsolatedEval({ packet, manifestSha256, output, adapter, args = [] }) {
  assertSupportedPlatform(process.platform);
  if (!/^[a-f0-9]{64}$/.test(manifestSha256 ?? '')) throw new Error('An external manifest SHA-256 is required');
  if (!Array.isArray(args) || args.some(arg => typeof arg !== 'string')) throw new Error('Adapter arguments must be strings');
  const packetRoot = fs.realpathSync(packet);
  const adapterPath = fs.realpathSync(adapter);
  const adapterStat = fs.lstatSync(adapterPath);
  if (!adapterStat.isFile()) throw new Error('Adapter must be a regular file');
  const destination = path.resolve(output);
  if (fs.existsSync(destination)) throw new Error('Output must not already exist');
  const parent = fs.realpathSync(path.dirname(destination));
  const outputPath = path.join(parent, path.basename(destination));
  const inside = (child, root) => child === root || child.startsWith(root + path.sep);
  if (inside(outputPath, packetRoot) || inside(packetRoot, outputPath) || inside(adapterPath, packetRoot) || inside(adapterPath, outputPath)) throw new Error('Packet, adapter and output must be separate');
  verifyPacket(packetRoot);
  if (hash(safeReadFile(path.join(packetRoot, 'manifest.json'))) !== manifestSha256) throw new Error('External manifest SHA-256 mismatch');
  const snapshotParent = fs.mkdtempSync(path.join(os.tmpdir(), 'isolated-eval-'));
  const snapshot = path.join(fs.realpathSync(snapshotParent), 'packet');
  try {
    fs.mkdirSync(snapshot, { mode: 0o700 });
    for (const file of listRegularFiles(packetRoot)) {
      const target = path.join(snapshot, file);
      fs.mkdirSync(path.dirname(target), { recursive: true, mode: 0o700 });
      fs.writeFileSync(target, safeReadFile(path.join(packetRoot, file)), { flag: 'wx', mode: 0o400 });
    }
    verifyPacket(snapshot);
    if (hash(safeReadFile(path.join(snapshot, 'manifest.json'))) !== manifestSha256) throw new Error('Snapshot manifest SHA-256 mismatch');
    fs.mkdirSync(outputPath, { mode: 0o700 });
    const runtime = fs.realpathSync(process.execPath);
    const profile = sandboxProfile({ packet: snapshot, output: outputPath, adapter: adapterPath, runtime });
    const result = spawnSync('/usr/bin/sandbox-exec', ['-p', profile, runtime, adapterPath, snapshot, outputPath, ...args], {
      cwd: outputPath, env: { PATH: '/usr/bin:/bin', TMPDIR: outputPath }, encoding: 'utf8', timeout: 120000, maxBuffer: 1024 * 1024,
    });
    if (result.error || result.status !== 0) throw new Error(`Sandboxed evaluator failed: ${result.error?.message || result.stderr?.trim() || `status ${result.status}, signal ${result.signal}`}`);
    return { status: 'completed', stdout: result.stdout, stderr: result.stderr, output: outputPath, manifestSha256 };
  } finally {
    fs.rmSync(snapshotParent, { recursive: true, force: true });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  try {
    const [packet, manifestSha256, output, adapter, ...args] = process.argv.slice(2);
    if (!packet || !manifestSha256 || !output || !adapter) throw new Error('Usage: run-isolated-eval.mjs PACKET MANIFEST_SHA256 NEW_OUTPUT TRUSTED_ADAPTER [ARGS...]');
    console.log(JSON.stringify(runIsolatedEval({ packet, manifestSha256, output, adapter, args })));
  } catch (error) { console.error(error.message); process.exitCode = 1; }
}
