import {sha256} from './release-files.mjs';
// Verify both signed ABI APKs and record the exact source used by publication.
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {createReadStream} from 'node:fs';
import {readFile,stat,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';

const root=new URL('../',import.meta.url);
const sdk=process.env.ANDROID_HOME||process.env.ANDROID_SDK_ROOT||
  'C:/Users/Quinjoa/AppData/Local/Android/sdk';
const aapt=`${sdk}/build-tools/36.1.0/aapt.exe`;
const apksigner=`${sdk}/build-tools/36.1.0/lib/apksigner.jar`;
const expectedCertificate='4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8';
function run(command,args){
  const result=spawnSync(command,args,{cwd:root,encoding:'utf8',windowsHide:true});
  assert.equal(result.status,0,`${command} failed: ${result.stderr||result.stdout}`);
  return result.stdout;
}
const pubspec=await readFile(new URL('apps/student_app/pubspec.yaml',root),'utf8');
const version=pubspec.match(/^version:\s*(\d+\.\d+\.\d+)\+(\d+)/m);
assert.ok(version,'Student app version is missing');
const versionName=version[1],build=Number(version[2]);
assert.ok(build>21,'Release build must exceed the installed build 21');
assert.equal(run('git',['status','--porcelain']).trim(),'','Commit source changes before building');
const sourceCommit=run('git',['rev-parse','HEAD']).trim();
const buildRecord=JSON.parse(await readFile(new URL('work/android-build.json',root),'utf8'));
assert.equal(buildRecord.sourceCommit,sourceCommit);
assert.equal(buildRecord.version,`${versionName}+${build}`);
assert.equal(buildRecord.clientConfigSha256,sha256(await readFile(new URL('supabase/client.local.json',root))));
const artifacts=[];
for(const [abi,file,offset] of [
  ['arm64-v8a','edulearn-android.apk',2000],
  ['armeabi-v7a','edulearn-android-32bit.apk',1000],
]){
  const path=new URL(`apps/student_app/build/app/outputs/flutter-apk/app-${abi}-release.apk`,root);
  const apkPath=fileURLToPath(path);
  const badging=run(aapt,['dump','badging',apkPath]);
  const packageLine=badging.match(/^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'/m);
  assert.ok(packageLine,`Package metadata missing: ${file}`);
  assert.equal(packageLine[1],'ph.edulearn.edulearn');
  assert.equal(Number(packageLine[2]),offset+build);
  assert.equal(packageLine[3],versionName);
  assert.ok(badging.includes(`'${abi}'`),`Wrong ABI: ${file}`);
  const signature=run('java',['-jar',apksigner,'verify','--verbose','--print-certs',apkPath]);
  assert.match(signature,/Verified using v2 scheme.*true/i);
  const certificate=signature.match(/Signer #1 certificate SHA-256 digest:\s*([0-9a-f:]+)/i)?.[1]?.replaceAll(':','').toLowerCase();
  assert.equal(certificate,expectedCertificate,`Unexpected release certificate: ${file}`);
  const hash=createHash('sha256');
  for await(const chunk of createReadStream(path))hash.update(chunk);
  const digest=hash.digest('hex');
  assert.equal(digest,buildRecord.artifacts[abi],'APK changed since build');
  artifacts.push({file,abi,bytes:(await stat(path)).size,sha256:digest,
    versionCode:Number(packageLine[2]),versionName,certificateSha256:certificate});
}
const candidate={sourceCommit,version:`${versionName}+${build}`,package:'ph.edulearn.edulearn',
  expectedCertificate,artifacts,builtAt:buildRecord.builtAt,
  clientConfigSha256:sha256(await readFile(new URL('supabase/client.local.json',root)))};
await writeFile(new URL('work/release-candidate.json',root),JSON.stringify(candidate,null,2));
console.log(JSON.stringify(candidate,null,2));
