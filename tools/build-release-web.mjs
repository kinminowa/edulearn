import {hashTree,sha256} from './release-files.mjs';
import {fingerprintPortal} from './fingerprint-portal.mjs';
// Build both portal bundles from a clean commit and record their provenance.
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {readFile,writeFile} from 'node:fs/promises';

const root=new URL('../',import.meta.url);
const git=(...args)=>spawnSync('git',args,{cwd:root,encoding:'utf8',windowsHide:true});
assert.equal(git('status','--porcelain').stdout.trim(),'','Commit source changes before building');
const sourceCommit=git('rev-parse','HEAD').stdout.trim();
const version=(await readFile(new URL('apps/student_app/pubspec.yaml',root),'utf8')).match(/^version:\s*(\S+)/m)?.[1];
const flutterRoot=process.env.FLUTTER_ROOT;
const executable=flutterRoot?`${flutterRoot}/bin/cache/dart-sdk/bin/dart.exe`:'C:/flutter/bin/flutter.bat';
const prefix=flutterRoot?[
  `--packages=${flutterRoot}/packages/flutter_tools/.dart_tool/package_config.json`,
  `${flutterRoot}/bin/cache/flutter_tools.snapshot`,
]:[];
const clientConfigSha256=sha256(await readFile(new URL('supabase/client.local.json',root)));
const bundles=[];
for(const app of ['teacher','admin']){
  const dir=new URL(`apps/${app}_web/`,root);
  const result=spawnSync(executable,[...prefix,
    'build','web','--release','--no-pub','--no-version-check','--wasm','--base-href',`/${app}/`,
    '--dart-define-from-file=../../supabase/client.local.json',
  ],{cwd:dir,shell:!flutterRoot,stdio:'inherit',windowsHide:true});
  assert.equal(result.status,0,`${app} web build failed`);
  // Before hashing, so the recorded evidence covers the rewritten bootstrap and hashed copies.
  await fingerprintPortal(new URL('build/web/',dir));
  const files=await hashTree(new URL('build/web/',dir));
  bundles.push({app,files});
}
assert.equal(git('rev-parse','HEAD').stdout.trim(),sourceCommit,'Source commit changed during portal builds');
assert.equal(git('status','--porcelain').stdout.trim(),'','Source changed during portal builds');
assert.equal(sha256(await readFile(new URL('supabase/client.local.json',root))),clientConfigSha256);
const output={sourceCommit,version,clientConfigSha256,builtAt:new Date().toISOString(),bundles};
await writeFile(new URL('work/web-build.json',root),JSON.stringify(output,null,2));
console.log(JSON.stringify(output,null,2));
