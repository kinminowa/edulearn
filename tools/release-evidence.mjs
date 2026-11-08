import assert from 'node:assert/strict';
export const requiredPortalFiles = ['index.html', 'flutter_bootstrap.js', 'main.dart.js', 'main.dart.mjs', 'main.dart.wasm', 'version.json'];

export function verifyPortalBundles(web, liveBundles) {
  assert.ok(Array.isArray(web.bundles), 'Portal bundle evidence is required');
  assert.deepEqual(web.bundles.map(bundle => bundle.app).sort(), ['admin', 'teacher'],
    'Exactly one admin and one teacher bundle are required');
  for (const bundle of web.bundles) for (const name of requiredPortalFiles) {
    assert.match(bundle.files?.[name] ?? '', /^[a-f0-9]{64}$/, `Missing candidate hash: ${bundle.app}/${name}`);
    assert.equal(liveBundles[`/${bundle.app}/${name}`], bundle.files[name],
      `Live ${bundle.app} ${name} differs from candidate`);
  }
}
