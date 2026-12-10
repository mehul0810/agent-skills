#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath, pathToFileURL } from 'node:url';

const name = '@mehul0810/agent-harness';
const dependency = `node_modules/${name}`;
const surfaces = ['bin', 'src', 'schemas', 'portable', 'contracts', 'package.json'];

export function verifyHarnessDeclaration(pkg, lockfile) {
  const declared = pkg?.devDependencies?.[name];
  const revision = typeof declared === 'string'
    ? /^https:\/\/github\.com\/mehul0810\/agent-harness\/archive\/([a-f0-9]{40})\.tar\.gz$/.exec(declared)?.[1]
    : undefined;
  const packages = lockfile?.packages;
  const resolved = packages?.[dependency];
  if (!revision || packages?.['']?.devDependencies?.[name] !== declared ||
      resolved?.resolved !== declared || typeof resolved.integrity !== 'string' || !resolved.integrity) {
    throw new Error('Harness pin/lock/integrity mismatch');
  }
  return { revision, integrity: resolved.integrity };
}

export function runtimeDigest(root) {
  const digest = crypto.createHash('sha256');
  function visit(relative) {
    const full = path.join(root, relative);
    const stat = fs.lstatSync(full);
    if (stat.isDirectory()) {
      for (const item of fs.readdirSync(full).sort()) visit(`${relative}/${item}`);
    } else if (stat.isFile()) {
      const data = fs.readFileSync(full);
      digest.update(`${relative}\0${data.length}\0`).update(data);
    } else throw new Error(`Non-regular harness runtime path: ${relative}`);
  }
  if (fs.realpathSync(root) !== root) throw new Error('Installed harness resolves outside its declared path');
  for (const relative of surfaces) visit(relative);
  return digest.digest('hex');
}

export function verify(root) {
  const json = file => JSON.parse(fs.readFileSync(path.join(root, file), 'utf8'));
  const { revision, integrity } = verifyHarnessDeclaration(json('package.json'), json('package-lock.json'));
  const receipt = json('contracts/installed-harness.json');
  if (receipt.revision !== revision || !receipt.integrity || integrity !== receipt.integrity) {
    throw new Error('Harness pin, lockfile and runtime receipt disagree');
  }
  if (runtimeDigest(path.join(root, dependency)) !== receipt.runtimeSha256) {
    throw new Error(`Installed harness runtime bytes do not match lockfile revision ${revision}; run npm ci`);
  }
  const adapter = 'portable/delivery_receipt.py';
  if (!fs.readFileSync(path.join(root, dependency, adapter))
    .equals(fs.readFileSync(path.join(root, 'blender-realistic-modeling/scripts/delivery_receipt.py')))) {
    throw new Error('Bundled Blender receipt adapter differs from the verified harness');
  }
  return revision;
}

if (process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url) {
  try {
    console.log(`Verified installed harness ${verify(fs.realpathSync(fileURLToPath(new URL('..', import.meta.url))))}`);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
