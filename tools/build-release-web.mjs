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
const bundles=[];
for(const app of ['teacher','admin']){
  const dir=new URL(`apps/${app}_web/`,root);
  const result=spawnSync('C:/flutter/bin/flutter.bat',[
    'build','web','--release','--wasm','--base-href',`/${app}/`,
    '--dart-define-from-file=../../supabase/client.local.json',
  ],{cwd:dir,shell:true,stdio:'inherit',windowsHide:true});
  assert.equal(result.status,0,`${app} web build failed`);
  const files={};
  for(const name of ['main.dart.js','main.dart.wasm']){
    const bytes=await readFile(new URL(`build/web/${name}`,dir));
    files[name]=createHash('sha256').update(bytes).digest('hex');
  }
  bundles.push({app,files});
}
const output={sourceCommit,version,bundles};
await writeFile(new URL('work/web-build.json',root),JSON.stringify(output,null,2));
console.log(JSON.stringify(output,null,2));
