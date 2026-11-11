import {hashTree,sha256} from './release-files.mjs';
import {cp,mkdir,readFile,writeFile,stat,rm} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {releaseTag} from './release-version.mjs';
const root=new URL('../',import.meta.url);
const preview=process.argv.includes('--preview');
const out=new URL(preview?'work/release-preview/':'work/live-web/',root);
const published=JSON.parse(await readFile(new URL('work/android-release.json',root),'utf8'));
assert.ok(preview||published.draft===false,'Production staging requires a published release; use --preview for review only');
const candidate=JSON.parse(await readFile(new URL('work/release-candidate.json',root),'utf8'));
const webBuild=JSON.parse(await readFile(new URL('work/web-build.json',root),'utf8'));
const pubspec=await readFile(new URL('apps/student_app/pubspec.yaml',root),'utf8');
const version=pubspec.match(/^version:\s*(\S+)/m)?.[1];
assert.equal(candidate.version,version);
assert.equal(published.version,version);
assert.equal(published.tag,releaseTag(version));
assert.equal(published.sourceCommit,candidate.sourceCommit);
assert.equal(webBuild.sourceCommit,candidate.sourceCommit,'Portal bundles must come from the APK source commit');
assert.equal(webBuild.version,version);
assert.equal(webBuild.clientConfigSha256,sha256(await readFile(new URL('supabase/client.local.json',root))));
assert.equal(candidate.clientConfigSha256,webBuild.clientConfigSha256);
const head=spawnSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8',windowsHide:true});
assert.equal(head.status,0);
assert.equal(head.stdout.trim(),candidate.sourceCommit,'Source commit changed after the release builds');
assert.equal(published.assets?.length,2,'Two matching release assets are required');
for(const artifact of candidate.artifacts){
  const asset=published.assets.find(item=>item.name===artifact.file);
  assert.ok(asset,`Missing release asset: ${artifact.file}`);
  assert.equal(asset.url,`https://github.com/kinminowa/edulearn-downloads/releases/download/${published.tag}/${artifact.file}`);
}
await rm(out,{recursive:true,force:true});
await mkdir(out,{recursive:true});
for(const app of ['teacher','admin']){
  const bundle=webBuild.bundles.find(item=>item.app===app);
  assert.ok(bundle,`Missing ${app} build record`);
  assert.deepEqual(await hashTree(new URL(`apps/${app}_web/build/web/`,root)),bundle.files,`${app} bundle changed after build`);
  await cp(new URL(`apps/${app}_web/build/web/`,root),new URL(`${app}/`,out),{recursive:true});
}
await mkdir(new URL('game-settings/',out),{recursive:true});
for(const name of ['q1_gameplay_setting.glb','q1_gameplay_setting.navigation.json']){
  await cp(new URL(`apps/student_app/assets/village/quarters/q1/${name}`,root),new URL(`game-settings/${name}`,out));
}
await mkdir(new URL('downloads/',out),{recursive:true});
const artifacts=[];
for(const [abi,name] of [['arm64-v8a','edulearn-android.apk'],['armeabi-v7a','edulearn-android-32bit.apk']]){
  const source=new URL(`apps/student_app/build/app/outputs/flutter-apk/app-${abi}-release.apk`,root);
  const destination=new URL(`downloads/${name}`,out);await cp(source,destination);
  const verified=candidate.artifacts.find(item=>item.file===name);
  artifacts.push({file:name,abi,bytes:(await stat(source)).size,
    sha256:createHash('sha256').update(await readFile(source)).digest('hex'),
    versionCode:verified.versionCode,versionName:verified.versionName,
    certificateSha256:verified.certificateSha256});
}
for(const artifact of artifacts){
  const verified=candidate.artifacts.find(item=>item.file===artifact.file);
  assert.deepEqual(artifact,{file:verified.file,abi:verified.abi,bytes:verified.bytes,
    sha256:verified.sha256,versionCode:verified.versionCode,versionName:verified.versionName,
    certificateSha256:verified.certificateSha256});
}
await writeFile(new URL('release.json',out),JSON.stringify({version,sourceCommit:candidate.sourceCommit,
  package:candidate.package,backend:'Supabase',scope:'connected-classroom-pilot',
  builtAt:candidate.builtAt,stagedAt:new Date().toISOString(),artifacts},null,2));
await writeFile(new URL('index.html',out),`<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="icon" type="image/png" href="/teacher/favicon.png">
<meta name="description" content="EduLearn connected classroom: learn on Android and manage your classroom on the web.">
<title>EduLearn · Your connected classroom</title>
<style>*{box-sizing:border-box}body{margin:0;background:#f5f7ef;color:#163b2d;font:17px/1.6 system-ui,sans-serif}main{max-width:1020px;margin:auto;padding:48px 24px}nav{font-weight:800;letter-spacing:.15em;font-size:16px}.tag{display:inline-block;margin-top:56px;padding:5px 14px;background:#e5ebd5;border-radius:30px;font-size:13px;font-weight:700}h1{font-size:clamp(38px,6vw,68px);line-height:1.08;letter-spacing:-.045em;max-width:740px;margin:20px 0}p{max-width:640px;color:#4f6658}section{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:18px;margin-top:36px}article{background:white;border:1px solid #dce5d8;border-radius:20px;padding:26px}h2{font-size:23px;margin:0}article p{font-size:15px;min-height:74px}a.button{display:block;text-align:center;background:#1d583b;color:white;padding:13px 18px;border-radius:10px;text-decoration:none;font-weight:700}a{color:#1d583b}.small{font-size:13px}aside{margin-top:34px;border-top:1px solid #dce5d8;padding-top:22px}footer{margin-top:32px;font-size:13px;color:#637568}</style>
<main><nav>EDULEARN</nav><span class="tag">Connected classroom pilot</span><h1>Learning that brings your classroom together.</h1>
<p>Students learn on Android. Teachers share lessons and quizzes, review submissions, and return grades from the web.</p>
<section><article><h2>For students</h2><p>Install EduLearn on Android 7 or newer. Join using the student number and code provided by your teacher.</p><a class="button" href="/downloads/edulearn-android.apk">Download Android app</a><p class="small">For older 32-bit phones: <a href="/downloads/edulearn-android-32bit.apk">download the 32-bit app</a>.</p></article>
<article><h2>For teachers</h2><p>Publish lessons and assessments, follow student progress, and give feedback using your approved teacher account.</p><a class="button" href="/teacher/">Open teacher portal</a></article>
<article><h2>For administrators</h2><p>Manage teacher accounts, classes, student enrollment, and class requests in your school workspace.</p><a class="button" href="/admin/">Open admin portal</a></article></section>
<aside><strong>First release</strong><p class="small">Includes enrollment, text and PDF lessons, quizzes, grading, and game progress. Attendance, messaging, schedules, rewards management, and school-wide report exports are planned for later releases.</p><p class="small">To install, open the APK on your Android phone and allow your browser to install it if prompted. An internet connection is required for classroom updates.</p></aside><footer>EduLearn · Classroom pilot · Android version 0.1.0 (4)</footer></main></html>`);
const indexPath=new URL('index.html',out);
const index=await readFile(indexPath,'utf8');
await writeFile(indexPath,index
  .replace('<strong>First release</strong>','<strong>Classroom pilot</strong>')
  .replace('Android version 0.1.0 (4)',`Android version ${version.replace('+',' (build ')}`+')')
  .replace('Attendance, messaging, schedules, rewards management, and school-wide report exports are planned for later releases.','Attendance, reminders, and classroom stream posts are included; other management features vary by role.'));
const config={hosting:{site:'edulearn-students-6f82',public:preview?'release-preview':'live-web',ignore:['firebase-live-hosting.json','**/.*','**/node_modules/**','**/*.apk'],
  // Sign-in pages must not be framed by other sites (clickjacking), and the
  // site uses no camera, microphone, location or payment features.
  headers:[{source:'**',headers:[{key:'Cache-Control',value:'no-cache'},{key:'X-Content-Type-Options',value:'nosniff'},{key:'Referrer-Policy',value:'strict-origin-when-cross-origin'},
      {key:'X-Frame-Options',value:'DENY'},{key:'Content-Security-Policy',value:"frame-ancestors 'none'"},
      {key:'Permissions-Policy',value:'camera=(), microphone=(), geolocation=(), payment=()'}]},
    // Firebase Hosting never answers 304 here, so no-cache files are fetched in
    // full on every visit. Fonts and icons change only with a design change.
    // App code is loaded through content-hashed names (tools/fingerprint-portal.mjs),
    // so those copies never change and can be cached for a year; the unhashed
    // main.dart.* and flutter_bootstrap.js stay no-cache.
    {source:'**/*.@(ttf|otf|woff2|png)',headers:[{key:'Cache-Control',value:'public, max-age=604800, stale-while-revalidate=86400'}]},
    {source:'**/main.dart.*.@(wasm|mjs|js)',headers:[{key:'Cache-Control',value:'public, max-age=31536000, immutable'}]},
    {source:'/game-settings/**',headers:[{key:'Access-Control-Allow-Origin',value:'*'}]},
    {source:'/downloads/**',headers:[{key:'Content-Type',value:'application/vnd.android.package-archive'},{key:'Content-Disposition',value:'attachment'}]}],
  redirects:published.assets.map(asset=>({source:`/downloads/${asset.name}`,destination:asset.url,type:302})),
  rewrites:[{source:'/teacher/**',destination:'/teacher/index.html'},{source:'/admin/**',destination:'/admin/index.html'}]}};
await writeFile(new URL(preview?'work/firebase-preview-hosting.json':'work/firebase-live-hosting.json',root),JSON.stringify(config,null,2));
console.log(JSON.stringify({staged:true,artifacts},null,2));
