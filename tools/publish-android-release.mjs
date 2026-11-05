// Uses Git's existing GitHub sign-in only in memory; credentials are never logged.
import {spawnSync} from 'node:child_process';
import {readFile,writeFile,stat} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {releaseTag} from './release-version.mjs';
assert.equal(['--check','--prepare','--publish'].filter(flag=>process.argv.includes(flag)).length,1,'Choose exactly one release action');
const root=new URL('../',import.meta.url);
const candidate=JSON.parse(await readFile(new URL('work/release-candidate.json',root),'utf8'));
const pubspec=await readFile(new URL('apps/student_app/pubspec.yaml',root),'utf8');
const version=pubspec.match(/^version:\s*(\S+)/m)?.[1];
assert.equal(candidate.version,version,'Candidate version must match pubspec');
assert.match(candidate.sourceCommit,/^[0-9a-f]{40}$/);
assert.equal(candidate.artifacts?.length,2,'Exactly two verified APKs are required');
assert.equal(candidate.package,'ph.edulearn.edulearn');
assert.equal(candidate.expectedCertificate,'4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8');
const git=(...args)=>spawnSync('git',args,{cwd:root,encoding:'utf8',windowsHide:true});
assert.equal(git('rev-parse','HEAD').stdout.trim(),candidate.sourceCommit,'Source commit changed after APK build');
assert.equal(git('status','--porcelain').stdout.trim(),'','Working tree must be clean');
const tag=releaseTag(version);
for(const [abi,name] of [['arm64-v8a','edulearn-android.apk'],['armeabi-v7a','edulearn-android-32bit.apk']]){
  const artifact=candidate.artifacts?.find(item=>item.abi===abi&&item.file===name);
  assert.ok(artifact,`Missing verified candidate artifact: ${name}`);
  assert.equal(artifact.certificateSha256,candidate.expectedCertificate);
  assert.equal(artifact.versionName,version.split('+')[0]);
  assert.equal(artifact.versionCode,Number(version.split('+')[1])+(abi==='arm64-v8a'?2000:1000));
  const path=new URL(`apps/student_app/build/app/outputs/flutter-apk/app-${abi}-release.apk`,root);
  assert.equal((await stat(path)).size,artifact.bytes);
  const hash=createHash('sha256');for await(const chunk of createReadStream(path))hash.update(chunk);
  assert.equal(hash.digest('hex'),artifact.sha256,`APK changed after verification: ${name}`);
}
const result=spawnSync('git',['credential','fill'],{input:'protocol=https\nhost=github.com\n\n',encoding:'utf8',windowsHide:true,env:{...process.env,GIT_TERMINAL_PROMPT:'0',GCM_INTERACTIVE:'Never'}});
const token=result.stdout?.split(/\r?\n/).find(line=>line.startsWith('password='))?.slice(9);
if(result.status!==0||!token)throw Error('No existing GitHub sign-in is available.');
const headers={Authorization:`Bearer ${token}`,Accept:'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28'};
async function api(path,options={}){
  const response=await fetch(path.startsWith('https:')?path:`https://api.github.com${path}`,{...options,headers:{...headers,...options.headers},signal:AbortSignal.timeout(900000)});
  if(!response.ok)throw Error(`GitHub request failed: HTTP ${response.status}`);
  return response.status===204?null:response.json();
}
const repo=await api('/repos/kinminowa/edulearn');
assert.equal(repo.private,true,'Source repository must remain private');
assert.equal(repo.permissions?.push,true,'GitHub sign-in cannot publish');
if(process.argv.includes('--check')){
  console.log(JSON.stringify({repository:repo.full_name,version,tag,sourceCommit:candidate.sourceCommit,canPublish:true}));
}else if(process.argv.includes('--prepare')||process.argv.includes('--publish')){
  // A separate public binary-only repository keeps the application source private.
  const downloads=await api('/repos/kinminowa/edulearn-downloads');
  if(downloads.private||!downloads.permissions?.push)throw Error('Download repository must be public and writable by the signed-in owner.');
  const endpoint='/repos/kinminowa/edulearn-downloads/releases';
  let release=(await api(endpoint+'?per_page=100')).find(r=>r.tag_name===tag);
  if(process.argv.includes('--prepare')){
    assert.ok(!release||(release.draft&&release.body?.includes(candidate.sourceCommit)),
      `Tag ${tag} belongs to a different or published release`);
    if(!release)release=await api(endpoint,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({
      tag_name:tag,target_commitish:downloads.default_branch,name:`EduLearn classroom pilot ${version}`,
      draft:true,prerelease:true,
      body:`EduLearn connected classroom pilot ${version}.\nSource commit: ${candidate.sourceCommit}\nIncludes the 28 October app and portal changes and later fixes. Android 7 or newer. Use ARM64 for most phones or ARMv7 for older 32-bit phones. Physical public-download acceptance remains required.`,
    })});
  }else{
    assert.ok(release,'A prepared release is required');
    assert.ok(release.body?.includes(candidate.sourceCommit),'Draft source commit differs from candidate');
    assert.equal(release.assets?.length,2,'Draft must contain exactly two APK assets');
  }
  const uploaded=[];
  for(const [abi,name] of [['arm64-v8a','edulearn-android.apk'],['armeabi-v7a','edulearn-android-32bit.apk']]){
    const path=new URL(`../apps/student_app/build/app/outputs/flutter-apk/app-${abi}-release.apk`,import.meta.url);
    const bytes=(await stat(path)).size;
    const hash=createHash('sha256');for await(const chunk of createReadStream(path))hash.update(chunk);
    const digest='sha256:'+hash.digest('hex');
    const verified=candidate.artifacts.find(artifact=>artifact.abi===abi);
    assert.equal(bytes,verified.bytes);
    assert.equal(digest,`sha256:${verified.sha256}`);
    const existing=release.assets.find(asset=>asset.name===name);
    if(existing){
      assert.equal(existing.size,bytes,`Existing asset size differs: ${name}`);
      assert.equal(existing.digest,digest,`Existing asset hash differs: ${name}`);
      uploaded.push({name,url:existing.browser_download_url});continue;
    }
    assert.ok(process.argv.includes('--prepare'),`Draft is missing ${name}`);
    console.log(`Uploading ${name} (${Math.round(bytes/1048576)} MB) as a stream...`);
    const asset=await api(release.upload_url.split('{')[0]+`?name=${name}`,{method:'POST',headers:{'Content-Type':'application/vnd.android.package-archive','Content-Length':String(bytes)},body:createReadStream(path,{highWaterMark:65536}),duplex:'half'});
    if(asset.digest!==digest)throw Error('Uploaded Android file failed SHA-256 verification');
    uploaded.push({name,url:asset.browser_download_url});
  }
  if(process.argv.includes('--publish')&&release.draft)release=await api(`${endpoint}/${release.id}`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({draft:false})});
  release=await api(`${endpoint}/${release.id}`);
  assert.equal(release.tag_name,tag);
  assert.equal(release.draft,!process.argv.includes('--publish'));
  assert.equal(release.assets.length,2);
  const assets=candidate.artifacts.map(artifact=>{
    const asset=release.assets.find(item=>item.name===artifact.file);
    assert.ok(asset);assert.equal(asset.size,artifact.bytes);
    assert.equal(asset.digest,`sha256:${artifact.sha256}`);
    const url=`https://github.com/kinminowa/edulearn-downloads/releases/download/${tag}/${artifact.file}`;
    if(!release.draft)assert.equal(asset.browser_download_url,url);
    return {name:artifact.file,url,observedUrl:asset.browser_download_url};
  });
  const output={version,tag,sourceCommit:candidate.sourceCommit,draft:release.draft,
    release:`https://github.com/kinminowa/edulearn-downloads/releases/tag/${tag}`,
    observedReleaseUrl:release.html_url,assets};
  await writeFile(new URL('../work/android-release.json',import.meta.url),JSON.stringify(output,null,2));
  console.log(JSON.stringify(output,null,2));
}else{
  throw Error('Choose --check, --prepare, or --publish explicitly.');
}
