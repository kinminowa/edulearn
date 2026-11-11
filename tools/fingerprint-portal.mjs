// Gives a portal's app code content-hashed names so browsers can cache it for a year.
// Firebase Hosting never answers 304, so the unhashed main.dart.* files (no-cache) were
// downloaded in full on every visit. flutter_bootstrap.js stays no-cache and is pointed at
// the hashed copies; the original files are kept so existing links and checks still work.
import {copyFile,readdir,readFile,rm,writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';

export const fingerprintedName=/^main\.dart\.[0-9a-f]{16}\.(wasm|mjs|js)$/;
const CONFIG=/_flutter\.buildConfig = (\{[^\n]*?\});/;
const PATH_KEYS=['mainWasmPath','jsSupportRuntimePath','mainJsPath'];

/** The app files a flutter_bootstrap.js loads, from its build config. */
export function bootstrapPaths(bootstrap){
  const match=bootstrap.match(CONFIG);
  if(!match)throw new Error('flutter_bootstrap.js has no build config');
  return JSON.parse(match[1]).builds.flatMap(build=>PATH_KEYS.filter(key=>build[key]).map(key=>build[key]));
}

/** Adds hashed copies of main.dart.{wasm,mjs,js} in `dir` and points the bootstrap at them. */
export async function fingerprintPortal(dir){
  for(const name of await readdir(dir))if(fingerprintedName.test(name))await rm(new URL(name,dir));
  const renamed={};
  for(const ext of ['wasm','mjs','js']){
    const original=`main.dart.${ext}`;
    let bytes;try{bytes=await readFile(new URL(original,dir));}catch{continue;}
    const hashed=`main.dart.${createHash('sha256').update(bytes).digest('hex').slice(0,16)}.${ext}`;
    await copyFile(new URL(original,dir),new URL(hashed,dir));
    renamed[original]=hashed;
  }
  const bootstrapUrl=new URL('flutter_bootstrap.js',dir);
  const bootstrap=await readFile(bootstrapUrl,'utf8');
  const match=bootstrap.match(CONFIG);
  if(!match)throw new Error('flutter_bootstrap.js has no build config');
  const config=JSON.parse(match[1]);
  let changed=0;
  for(const build of config.builds)for(const key of PATH_KEYS){
    if(build[key]&&renamed[build[key]]){build[key]=renamed[build[key]];changed++;}
  }
  if(!changed)throw new Error('No app files in the build config were fingerprinted');
  await writeFile(bootstrapUrl,bootstrap.replace(match[0],()=>`_flutter.buildConfig = ${JSON.stringify(config)};`));
  return renamed;
}
