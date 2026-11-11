import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,readFile,readdir,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {fingerprintPortal,bootstrapPaths,fingerprintedName} from './fingerprint-portal.mjs';

// Shaped like Flutter 3.41's generated bootstrap: the loader code mentions main.dart.js as a
// fallback too, which must be left alone.
const bootstrap=`(()=>{var d="main.dart.js";function load(){return d}})();
if (!window._flutter) { window._flutter = {}; }
_flutter.buildConfig = {"engineRevision":"425cfb54","builds":[{"compileTarget":"dart2wasm","renderer":"skwasm","mainWasmPath":"main.dart.wasm","jsSupportRuntimePath":"main.dart.mjs"},{"compileTarget":"dart2js","renderer":"canvaskit","mainJsPath":"main.dart.js"}]};
_flutter.loader.load();
`;
const hash=text=>createHash('sha256').update(text).digest('hex').slice(0,16);

async function portal(){
  const dir=await mkdtemp(join(tmpdir(),'portal-'));
  await writeFile(join(dir,'main.dart.wasm'),'wasm-bytes');
  await writeFile(join(dir,'main.dart.mjs'),'mjs-bytes');
  await writeFile(join(dir,'main.dart.js'),'js-bytes');
  await writeFile(join(dir,'flutter_bootstrap.js'),bootstrap);
  return dir;
}

test('app code gets content-hashed copies and the bootstrap loads them', async () => {
  const dir=await portal();
  try{
    await fingerprintPortal(pathToFileURL(dir+'/'));
    const rewritten=await readFile(join(dir,'flutter_bootstrap.js'),'utf8');
    assert.deepEqual(bootstrapPaths(rewritten),
      [`main.dart.${hash('wasm-bytes')}.wasm`,`main.dart.${hash('mjs-bytes')}.mjs`,`main.dart.${hash('js-bytes')}.js`]);
    for(const name of bootstrapPaths(rewritten))assert.match(name,fingerprintedName);
    // Copies are identical; originals stay for links and release checks; the loader fallback is untouched.
    assert.equal(await readFile(join(dir,`main.dart.${hash('wasm-bytes')}.wasm`),'utf8'),'wasm-bytes');
    assert.equal(await readFile(join(dir,'main.dart.wasm'),'utf8'),'wasm-bytes');
    assert.ok(rewritten.startsWith('(()=>{var d="main.dart.js"'));
  }finally{await rm(dir,{recursive:true,force:true});}
});

test('a rebuild replaces stale hashed copies instead of accumulating them', async () => {
  const dir=await portal();
  try{
    await fingerprintPortal(pathToFileURL(dir+'/'));
    await writeFile(join(dir,'main.dart.wasm'),'new-wasm');
    await writeFile(join(dir,'flutter_bootstrap.js'),bootstrap);
    await fingerprintPortal(pathToFileURL(dir+'/'));
    const wasm=(await readdir(dir)).filter(name=>fingerprintedName.test(name)&&name.endsWith('.wasm'));
    assert.deepEqual(wasm,[`main.dart.${hash('new-wasm')}.wasm`]);
  }finally{await rm(dir,{recursive:true,force:true});}
});

test('a bootstrap without a build config is rejected rather than silently skipped', async () => {
  const dir=await portal();
  try{
    await writeFile(join(dir,'flutter_bootstrap.js'),'_flutter.loader.load();');
    await assert.rejects(fingerprintPortal(pathToFileURL(dir+'/')),/no build config/);
  }finally{await rm(dir,{recursive:true,force:true});}
});
