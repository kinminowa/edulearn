import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyPortalBundles, requiredPortalFiles} from './release-evidence.mjs';

const hash = 'a'.repeat(64);
const bundle = app => ({app, files: Object.fromEntries(requiredPortalFiles.map(name => [name, hash]))});
const live = Object.fromEntries(['teacher', 'admin'].flatMap(app =>
  requiredPortalFiles.map(name => [`/${app}/${name}`, hash])));

test('both complete portal bundles match the observed deployment', () => {
  verifyPortalBundles({bundles: [bundle('teacher'), bundle('admin')]}, live);
});
test('missing or duplicate portal evidence cannot silently pass', () => {
  for (const bundles of [[], [bundle('teacher')], [bundle('teacher'), bundle('teacher')]]) {
    assert.throws(() => verifyPortalBundles({bundles}, live));
  }
});
test('missing hashes on both sides cannot count as a match', () => {
  assert.throws(() => verifyPortalBundles({bundles: [
    {app: 'teacher', files: {}}, {app: 'admin', files: {}},
  ]}, {}));
});
test('changed deployed bytes are rejected', () => {
  assert.throws(() => verifyPortalBundles({bundles: [bundle('teacher'), bundle('admin')]},
    {...live, '/admin/main.dart.wasm': 'b'.repeat(64)}));
});
test('missing deployed wasm or changed bootstrap is rejected', () => {
  const web = {bundles: [bundle('teacher'), bundle('admin')]};
  const missing = {...live};
  delete missing['/teacher/main.dart.wasm'];
  assert.throws(() => verifyPortalBundles(web, missing));
  assert.throws(() => verifyPortalBundles(web, {...live, '/admin/flutter_bootstrap.js': 'b'.repeat(64)}));
});
