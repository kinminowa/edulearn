// Uses Git's existing GitHub sign-in only in memory; credentials are never logged.
import {spawnSync} from 'node:child_process';
import {readFile,writeFile,stat} from 'node:fs/promises';
import {createReadStream} from 'node:fs';
import {createHash} from 'node:crypto';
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
if(process.argv.includes('--refresh')){
  const release=await api('/repos/kinminowa/edulearn-downloads/releases/tags/classroom-pilot-v0.1.0-4');
  const output={release:release.html_url,assets:release.assets.map(asset=>({name:asset.name,url:asset.browser_download_url}))};
  await writeFile(new URL('../work/android-release.json',import.meta.url),JSON.stringify(output,null,2));
  console.log(JSON.stringify(output,null,2));
}else if(process.argv.includes('--check')){
  console.log(JSON.stringify({repository:repo.full_name,private:repo.private,canPublish:repo.permissions?.push===true}));
}else{
  // A separate public binary-only repository keeps the application source private.
  let downloads;
  const lookup=await fetch('https://api.github.com/repos/kinminowa/edulearn-downloads',{headers});
  if(lookup.status===404){
    downloads=await api('/user/repos',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({name:'edulearn-downloads',description:'Official EduLearn signed Android classroom pilot downloads. Binary distribution only.',private:false,auto_init:true})});
  }else if(lookup.ok){downloads=await lookup.json();}else{throw Error(`Download repository lookup failed: HTTP ${lookup.status}`);}
  if(downloads.private||!downloads.permissions?.push)throw Error('Download repository must be public and writable by the signed-in owner.');
  const endpoint='/repos/kinminowa/edulearn-downloads/releases';
  const tag='classroom-pilot-v0.1.0-4';
  let release=(await api(endpoint+'?per_page=100')).find(r=>r.tag_name===tag);
  if(!release)release=await api(endpoint,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({tag_name:tag,target_commitish:downloads.default_branch,name:'EduLearn Home and gameplay settings 0.1.0 (4)',draft:true,prerelease:true,body:'Centered Home character caption, edge-free soft glow, and chapter-map artwork rendered from the new settings. Updated Home screen and q1_gameplay_setting through q4_gameplay_setting, including Q1 frame removal and distance-matched walk animation playback. Signed Android pilot connected to the live Supabase classroom. Android 7 or newer. Use the ARM64 APK for most phones; ARMv7 is for older 32-bit phones. Includes enrollment, lessons, quizzes, grading, and game progress. Attendance, messaging, schedules, rewards management, and school-wide exports are deferred. Web portals: https://edulearn-students-6f82.web.app/ . Browser and physical-phone acceptance remains outstanding.'})});
  const uploaded=[];
  for(const [abi,name] of [['arm64-v8a','edulearn-android.apk'],['armeabi-v7a','edulearn-android-32bit.apk']]){
    const path=new URL(`../apps/student_app/build/app/outputs/flutter-apk/app-${abi}-release.apk`,import.meta.url);
    const bytes=(await stat(path)).size;
    const hash=createHash('sha256');for await(const chunk of createReadStream(path))hash.update(chunk);
    const digest='sha256:'+hash.digest('hex');
    const existing=release.assets.find(asset=>asset.name===name);
    if(existing?.state==='uploaded'&&existing.size===bytes&&existing.digest===digest){uploaded.push({name,url:existing.browser_download_url});continue;}
    const replacePublished=existing&&!release.draft;
    const uploadName=replacePublished?name.replace(/\.apk$/,'.pending.apk'):name;
    if(existing&&!replacePublished)await api(`/repos/kinminowa/edulearn-downloads/releases/assets/${existing.id}`,{method:'DELETE'});
    console.log(`Uploading ${name} (${Math.round(bytes/1048576)} MB) as a stream...`);
    let asset=await api(release.upload_url.split('{')[0]+`?name=${uploadName}`,{method:'POST',headers:{'Content-Type':'application/vnd.android.package-archive','Content-Length':String(bytes)},body:createReadStream(path,{highWaterMark:65536}),duplex:'half'});
    if(asset.digest!==digest)throw Error('Uploaded Android file failed SHA-256 verification');
    if(replacePublished){
      await api(`/repos/kinminowa/edulearn-downloads/releases/assets/${existing.id}`,{method:'DELETE'});
      asset=await api(`/repos/kinminowa/edulearn-downloads/releases/assets/${asset.id}`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({name})});
    }
    uploaded.push({name,url:asset.browser_download_url});
  }
  const published=await api(`${endpoint}/${release.id}`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({draft:false})});
  const output={release:published.html_url,assets:published.assets.map(asset=>({name:asset.name,url:asset.browser_download_url}))};
  await writeFile(new URL('../work/android-release.json',import.meta.url),JSON.stringify(output,null,2));
  console.log(JSON.stringify(output,null,2));
}
