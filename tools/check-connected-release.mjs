import {sha256} from './release-files.mjs';
import {verifyPortalBundles,requiredPortalFiles} from './release-evidence.mjs';
import {bootstrapPaths} from './fingerprint-portal.mjs';
import assert from 'node:assert/strict';
import {readFile,writeFile} from 'node:fs/promises';
import {releaseTag} from './release-version.mjs';
import {createHash} from 'node:crypto';
import {checkPortalSignIn,readAccounts} from './portal-sign-in.mjs';
const site='https://edulearn-students-6f82.web.app';
const checks=[];
const liveBundles={};
let manifest;
const mode={baseline:process.argv.includes('--baseline'),fullDownload:process.argv.includes('--full-download')};
async function saveReport(report){
  const evidenceName=`connected-release-${mode.baseline?'baseline':'verification'}-${report.checkedAt.replace(/[:.]/g,'-')}.json`;
  const json=JSON.stringify(report,null,2);
  await writeFile(new URL(`../work/${evidenceName}`,import.meta.url),json,{flag:'wx'});
  await writeFile(new URL(`../work/connected-release-${mode.baseline?'baseline':'verification'}.json`,import.meta.url),json);
}
try {
for(const app of ['', '/teacher/','/admin/']){
  const response=await fetch(site+app,{signal:AbortSignal.timeout(60000)});
  assert.equal(response.status,200,`Page unavailable: ${app||'/'}`);
  const html=await response.text();
  if(app){assert.ok(html.includes(`<base href="${app}">`));
    const js=await fetch(site+app+'main.dart.js',{signal:AbortSignal.timeout(60000)});
    assert.equal(js.status,200);const jsBytes=Buffer.from(await js.arrayBuffer());
    liveBundles[app+'main.dart.js']=sha256(jsBytes);
    const builds=[['main.dart.js',jsBytes.toString('utf8')]];
    // A --wasm build also ships main.dart.wasm, which most browsers run instead.
    // Missing files are rewritten to index.html, so recognize wasm by its magic bytes.
    const wasm=await fetch(site+app+'main.dart.wasm',{signal:AbortSignal.timeout(60000)});
    const bytes=Buffer.from(await wasm.arrayBuffer());
    if(wasm.status===200&&bytes.subarray(0,4).equals(Buffer.from([0,0x61,0x73,0x6d])))builds.push(['main.dart.wasm',bytes.toString('latin1')]);
    for(const [file,code] of builds){
      if(file.endsWith('.wasm'))liveBundles[app+file]=sha256(bytes);
      assert.ok(code.includes('lxehcxtccgjlhzovsuzz.supabase.co'),`${app}${file} points to a different backend`);
      // The client's key validator contains the literal prefix as a rejection rule.
      assert.ok(!/sb_secret_[A-Za-z0-9_-]{20,}/.test(code),`${app}${file} contains a secret key`);
      for(const match of code.matchAll(/eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g)){
        let payload;try{payload=JSON.parse(Buffer.from(match[0].split('.')[1],'base64url').toString());}catch{continue;}
        assert.notEqual(payload.role,'service_role',`${app}${file} contains an administrative JWT`);
      }
    }
  }else{assert.ok(html.includes('Download Android app'));}
  checks.push({page:app||'/',http:response.status});
}
// Hashes cannot show that a portal starts (a build missing its asset manifests passed every
// hash check with a blank page), so open both portals in Chrome and sign in with the labelled
// production demo accounts. Signing in only reads; nothing is created or changed.
const accounts=await readAccounts();
assert.equal(accounts.project,'lxehcxtccgjlhzovsuzz','The sign-in accounts file is not for the production project');
const signIn=await checkPortalSignIn({accounts,sites:[
  {name:'teacher',role:'teacher',url:site+'/teacher/'},
  {name:'admin',role:'admin',url:site+'/admin/'},
]});
checks.push({portalSignIn:signIn});
for(const result of signIn)assert.equal(result.status,'PASS',result.error);
const manifestResponse=await fetch(site+'/release.json');assert.equal(manifestResponse.status,200);
manifest=await manifestResponse.json();
const tag=releaseTag(manifest.version);
if(!process.argv.includes('--baseline')){
  const expected=JSON.parse(await readFile(new URL('../work/release-candidate.json',import.meta.url),'utf8'));
  assert.equal(manifest.version,expected.version,'Live version is not the release candidate');
  assert.equal(manifest.sourceCommit,expected.sourceCommit,'Live source commit differs');
  assert.equal(manifest.package,expected.package);
  assert.deepEqual(manifest.artifacts,expected.artifacts,'Live APK manifest differs from the verified candidate');
  const web=JSON.parse(await readFile(new URL('../work/web-build.json',import.meta.url),'utf8'));
  assert.equal(web.sourceCommit,expected.sourceCommit);
  for(const app of ['teacher','admin']) for(const name of requiredPortalFiles){
    const path=`/${app}/${name}`;
    if(liveBundles[path])continue;
    const response=await fetch(site+path,{signal:AbortSignal.timeout(60000)});
    assert.equal(response.status,200,`Missing portal file: ${path}`);
    liveBundles[path]=sha256(Buffer.from(await response.arrayBuffer()));
  }
  verifyPortalBundles(web,liveBundles);
  // The files browsers actually load are the ones the live bootstrap names (hashed copies).
  for(const bundle of web.bundles){
    const bootstrap=await (await fetch(`${site}/${bundle.app}/flutter_bootstrap.js`,{signal:AbortSignal.timeout(60000)})).text();
    for(const name of bootstrapPaths(bootstrap)){
      const path=`/${bundle.app}/${name}`;
      if(!liveBundles[path]){
        const response=await fetch(site+path,{signal:AbortSignal.timeout(60000)});
        assert.equal(response.status,200,`Missing loaded file: ${path}`);
        liveBundles[path]=sha256(Buffer.from(await response.arrayBuffer()));
      }
      assert.equal(liveBundles[path],bundle.files[name],`Live ${path} differs from candidate`);
    }
  }
  checks.push({portalHashesVerified:true,files:liveBundles});
  for(const name of ['q1_gameplay_setting.glb','q1_gameplay_setting.navigation.json']){
    const response=await fetch(`${site}/game-settings/${name}`,{signal:AbortSignal.timeout(120000)});
    assert.equal(response.status,200);
    assert.equal(sha256(Buffer.from(await response.arrayBuffer())),sha256(await readFile(new URL(`../apps/student_app/assets/village/quarters/q1/${name}`,import.meta.url))),`Live game asset differs: ${name}`);
  }
}
const releaseResponse=await fetch('https://api.github.com/repos/kinminowa/edulearn-downloads/releases/tags/'+tag,{headers:{Accept:'application/vnd.github+json'}});
assert.equal(releaseResponse.status,200);const release=await releaseResponse.json();assert.equal(release.draft,false);
for(const artifact of manifest.artifacts){
  const asset=release.assets.find(asset=>asset.name===artifact.file);assert.ok(asset);
  assert.equal(asset.size,artifact.bytes);assert.equal(asset.digest,`sha256:${artifact.sha256}`);
  const redirect=await fetch(site+`/downloads/${artifact.file}`,{method:'HEAD',redirect:'manual'});
  assert.equal(redirect.status,302);assert.equal(redirect.headers.get('location'),asset.browser_download_url);
  const download=await fetch(asset.browser_download_url,{method:'HEAD',signal:AbortSignal.timeout(60000)});
  assert.equal(download.status,200);assert.equal(Number(download.headers.get('content-length')),artifact.bytes);
  if(process.argv.includes('--full-download')){
    const response=await fetch(site+`/downloads/${artifact.file}`,{signal:AbortSignal.timeout(900000)});
    assert.equal(response.status,200);
    const hash=createHash('sha256');
    let bytes=0;
    for await(const chunk of response.body){hash.update(chunk);bytes+=chunk.length;}
    assert.equal(bytes,artifact.bytes,'Downloaded APK size differs from manifest');
    assert.equal(hash.digest('hex'),artifact.sha256,'Downloaded APK hash differs from manifest');
  }
  checks.push({download:artifact.file,http:200,metadataChecksumVerified:true,downloadHashVerified:process.argv.includes('--full-download')});
}
const report={status:'PASS',version:manifest.version,sourceCommit:manifest.sourceCommit,checkedAt:new Date().toISOString(),mode,checks};
// Preserve each completed run: a later metadata-only check must not erase the
// earlier full-download evidence. The familiar path remains the latest result.
await saveReport(report);
console.log(JSON.stringify(report,null,2));
} catch(error) {
  try {
    await saveReport({status:'FAIL',version:manifest?.version,sourceCommit:manifest?.sourceCommit,checkedAt:new Date().toISOString(),mode,checks,error:{name:error.name,message:error.message}});
  } catch(reportError) {
    console.error('Unable to save failure evidence:',reportError.message);
  }
  throw error;
}
