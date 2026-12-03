// Opt-in target check. Serves one known GLB and pinned loader modules entirely in memory.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const [toolRoot, chrome, asset] = process.argv.slice(2);
assert.equal(process.argv.length, 5, 'Usage: node check_textured_browser.mjs TEST_TOOL_ROOT CHROME_BINARY FIXTURE.glb');
const modules = path.resolve(toolRoot, 'node_modules');
const versions = { three: '0.180.0', 'playwright-core': '1.64.1' };
for (const [name, version] of Object.entries(versions)) {
  const installed = JSON.parse(await readFile(path.join(modules, name, 'package.json'), 'utf8'));
  assert.equal(installed.name, name, 'Unexpected browser probe package');
  assert.equal(installed.version, version, `Browser probe expects ${name}@${version}`);
}
const { chromium } = await import(pathToFileURL(path.join(modules, 'playwright-core/index.mjs')));
const origin = 'http://blender-fixture.invalid';
const glb = await readFile(path.resolve(asset));
const routes = new Map([
  ['/asset.glb', ['model/gltf-binary', glb]],
  ['/', ['text/html', '<!doctype html><script type="importmap">{"imports":{"three":"/build/three.module.js"}}</script>']],
]);
for (const file of ['build/three.module.js', 'build/three.core.js', 'examples/jsm/loaders/GLTFLoader.js',
  'examples/jsm/utils/BufferGeometryUtils.js']) {
  routes.set('/' + file, ['text/javascript', await readFile(path.join(modules, 'three', file))]);
}

const browser = await chromium.launch({ executablePath: path.resolve(chrome), headless: true, timeout: 30000,
  chromiumSandbox: true, args: ['--disable-background-networking'] });
try {
  const page = await browser.newPage({ serviceWorkers: 'block' });
  const blocked = [];
  await page.route('**/*', async (request) => {
    const url = new URL(request.request().url());
    const reply = url.origin === origin && routes.get(url.pathname);
    if (!reply) {
      blocked.push(url.origin + url.pathname);
      await request.abort();
    } else {
      const [contentType, body] = reply;
      await request.fulfill({ status: 200, contentType, body });
    }
  });
  await page.goto(origin, { timeout: 30000 });
  const report = await page.evaluate(async () => {
    const T = await import('/build/three.module.js');
    const { GLTFLoader } = await import('/examples/jsm/loaders/GLTFLoader.js');
    const fail = (reason) => { throw new Error(reason); };
    const { scene: model } = await new GLTFLoader().loadAsync('/asset.glb');
    const meshes = [];
    model.traverse(obj => { if (obj.isMesh) meshes.push(obj); });
    if (meshes.length !== 1 || Array.isArray(meshes[0].material)) fail('Expected one fixture mesh and material');
    const mesh = meshes[0], material = mesh.material;
    if (!mesh.geometry.attributes.uv?.count || !material.normalMap?.image || !material.roughnessMap?.image) {
      fail('Target loader did not bind UVs, normal map and roughness map');
    }
    if (material.normalMap.colorSpace !== T.NoColorSpace || material.roughnessMap.colorSpace !== T.NoColorSpace) {
      fail('Target loader applied a color transform to a data map');
    }

    const scene = new T.Scene();
    const size = 256;
    const renderer = new T.WebGLRenderer({ antialias: false });
    const target = new T.WebGLRenderTarget(size, size);
    renderer.setClearColor(0);
    renderer.setRenderTarget(target);
    const bounds = new T.Box3().setFromObject(model);
    const extent = bounds.getSize(new T.Vector3()).length();
    if (!Number.isFinite(extent) || extent <= 0) fail('Target bounds are invalid');
    model.position.sub(bounds.getCenter(new T.Vector3()));
    model.position.multiplyScalar(1 / extent);
    model.scale.multiplyScalar(1 / extent);
    scene.add(model, new T.AmbientLight(0xffffff, .4));
    const camera = new T.PerspectiveCamera(37, 1, .01, 100);
    camera.position.set(.3, 1.6, .55);
    camera.lookAt(0, 0, 0);
    const key = new T.DirectionalLight(0xffffff, 4);
    key.position.set(-.3, 1.6, -.55);
    scene.add(key);

    function pixels() {
      renderer.render(scene, camera);
      const data = new Uint8Array(size * size * 4);
      renderer.readRenderTargetPixels(target, 0, 0, size, size, data);
      return data;
    }
    const baseline = pixels();
    function compareWithout(key) {
      const map = material[key];
      material[key] = null;
      material.needsUpdate = true;
      const variant = pixels();
      material[key] = map;
      material.needsUpdate = true;
      let changed = 0;
      for (let i = 0; i < baseline.length; i += 4) {
        if (Math.max(Math.abs(variant[i] - baseline[i]), Math.abs(variant[i + 1] - baseline[i + 1]),
          Math.abs(variant[i + 2] - baseline[i + 2])) > 2) changed++;
      }
      return changed;
    }
    try {
      const normalPixels = compareWithout('normalMap');
      const roughnessPixels = compareWithout('roughnessMap');
      if (normalPixels < 30 || roughnessPixels < 30) fail(`Missing map contribution in target render: ${normalPixels}/${roughnessPixels}`);
      const context = renderer.getContext();
      const debug = context.getExtension('WEBGL_debug_renderer_info');
      return { threeRevision: T.REVISION, normalPixels, roughnessPixels, dimensions: [size, size],
        renderer: debug ? context.getParameter(debug.UNMASKED_RENDERER_WEBGL) : context.getParameter(context.RENDERER) };
    } finally {
      target.dispose();
      renderer.dispose();
    }
  });
  assert.deepEqual(blocked, [], 'Unexpected browser request');
  console.log(JSON.stringify({ ...report, browser: browser.version(), dependencyVersions: versions,
    assetSha256: createHash('sha256').update(glb).digest('hex') }, null, 2));
} finally {
  await browser.close();
}
