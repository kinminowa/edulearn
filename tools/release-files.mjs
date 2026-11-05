import {readdir,readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
export const sha256=bytes=>createHash('sha256').update(bytes).digest('hex');
export async function hashTree(root,prefix=''){
  const files={};
  for(const entry of (await readdir(new URL(prefix,root),{withFileTypes:true})).sort((a,b)=>a.name.localeCompare(b.name))){
    const name=prefix+entry.name;
    if(entry.isDirectory())Object.assign(files,await hashTree(root,name+'/'));
    else if(entry.isFile())files[name]=sha256(await readFile(new URL(name,root)));
    else throw Error(`Unsupported release entry: ${name}`);
  }
  return files;
}
