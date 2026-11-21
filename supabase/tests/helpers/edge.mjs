// Runs a Deno Edge Function under Node for tests: esbuild bundles it (including ../_shared),
// the Supabase client is replaced by a stub, and npm: specifiers map to local devDependencies.
import {build} from 'esbuild';
import {mkdir} from 'node:fs/promises';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {crc32,deflateRawSync} from 'node:zlib';
import {randomUUID} from 'node:crypto';

const root=new URL('../../',import.meta.url);
const npmMap={'npm:unpdf@2.2.1':'unpdf','npm:mammoth@1.13.0':'mammoth'};
const edgeShim={name:'edge-shim',setup(b){
  b.onResolve({filter:/^npm:@supabase\/supabase-js/},()=>({path:'supabase',namespace:'shim'}));
  b.onResolve({filter:/^npm:(@anthropic-ai|zod)/},a=>({path:a.path,namespace:'unavailable'}));
  b.onResolve({filter:/^npm:/},a=>({path:npmMap[a.path]??a.path.slice(4),external:true}));
  b.onLoad({filter:/.*/,namespace:'shim'},()=>({contents:'export const createClient=(...a)=>globalThis.__edgeCreateClient(...a);',loader:'js'}));
  b.onLoad({filter:/.*/,namespace:'unavailable'},()=>({contents:'throw new Error("not available in tests");',loader:'js'}));
}};

/** Bundles functions/<name>/index.ts and returns {call, env}. client() builds the stub per request. */
export async function loadEdge(name,{env={},client}) {
  const out=new URL(`.test-build/${name}-${randomUUID()}.mjs`,root);
  await mkdir(new URL('.test-build/',root),{recursive:true});
  await build({entryPoints:[fileURLToPath(new URL(`functions/${name}/index.ts`,root))],bundle:true,format:'esm',
    platform:'node',target:'node22',outfile:fileURLToPath(out),plugins:[edgeShim],external:['node:*'],logLevel:'silent'});
  let handler;const vars={SUPABASE_URL:'https://x.invalid',SUPABASE_SERVICE_ROLE_KEY:'service',SUPABASE_ANON_KEY:'anon',...env};
  globalThis.Deno={env:{get:k=>vars[k]},serve:fn=>{handler=fn;}};
  globalThis.__edgeCreateClient=()=>client();
  await import(pathToFileURL(fileURLToPath(out)).href);
  const call=async(body,{bearer='Bearer t',headers={}}={})=>{
    const r=await handler(new Request(`https://x.invalid/${name}`,{method:'POST',headers:{...(bearer?{authorization:bearer}:{}),...headers},body:JSON.stringify(body)}));
    return {status:r.status,body:await r.json()};
  };
  return {call,env:vars};
}

/** Bundles a _shared module for direct unit tests. */
export async function loadShared(file) {
  const out=new URL(`.test-build/shared-${randomUUID()}.mjs`,root);
  await mkdir(new URL('.test-build/',root),{recursive:true});
  await build({entryPoints:[fileURLToPath(new URL(`functions/_shared/${file}`,root))],bundle:true,format:'esm',
    platform:'node',target:'node22',outfile:fileURLToPath(out),plugins:[edgeShim],external:['node:*'],logLevel:'silent'});
  globalThis.Deno??={env:{get:()=>undefined}};
  return import(pathToFileURL(fileURLToPath(out)).href);
}

/** A real one-page PDF with a text layer (Helvetica), or no text at all when lines is empty. */
export function makePdf(lines) {
  const esc=s=>s.replace(/[\\()]/g,m=>'\\'+m);
  const content=lines.length?`BT /F1 11 Tf 50 780 Td 14 TL ${lines.map(l=>`(${esc(l)}) Tj T*`).join(' ')} ET`:'0 0 1 rg 50 50 200 200 re f';
  const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    `<< /Length ${Buffer.byteLength(content)} >>\nstream\n${content}\nendstream`,'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'];
  let pdf='%PDF-1.4\n';const offsets=[];
  objects.forEach((o,i)=>{offsets.push(Buffer.byteLength(pdf));pdf+=`${i+1} 0 obj\n${o}\nendobj\n`;});
  const xref=Buffer.byteLength(pdf);
  pdf+=`xref\n0 ${objects.length+1}\n0000000000 65535 f \n${offsets.map(o=>`${String(o).padStart(10,'0')} 00000 n \n`).join('')}`;
  pdf+=`trailer\n<< /Size ${objects.length+1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
  return Buffer.from(pdf,'latin1');
}

/** A minimal valid DOCX (zip) with one paragraph per entry. */
export function makeDocx(paragraphs) {
  const xmlEsc=s=>s.replace(/[<>&]/g,c=>({'<':'&lt;','>':'&gt;','&':'&amp;'})[c]);
  const files={
    '[Content_Types].xml':'<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
    '_rels/.rels':'<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/document.xml':`<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>${paragraphs.map(p=>`<w:p><w:r><w:t xml:space="preserve">${xmlEsc(p)}</w:t></w:r></w:p>`).join('')}</w:body></w:document>`,
  };
  const locals=[],centrals=[];let offset=0;
  for(const [name,text] of Object.entries(files)) {
    const data=Buffer.from(text),packed=deflateRawSync(data),nameBuf=Buffer.from(name),crc=crc32(data);
    const local=Buffer.alloc(30);local.writeUInt32LE(0x04034b50,0);local.writeUInt16LE(20,4);local.writeUInt16LE(8,8);
    local.writeUInt32LE(crc,14);local.writeUInt32LE(packed.length,18);local.writeUInt32LE(data.length,22);local.writeUInt16LE(nameBuf.length,26);
    const central=Buffer.alloc(46);central.writeUInt32LE(0x02014b50,0);central.writeUInt16LE(20,4);central.writeUInt16LE(20,6);central.writeUInt16LE(8,10);
    central.writeUInt32LE(crc,16);central.writeUInt32LE(packed.length,20);central.writeUInt32LE(data.length,24);central.writeUInt16LE(nameBuf.length,28);central.writeUInt32LE(offset,42);
    locals.push(local,nameBuf,packed);centrals.push(central,nameBuf);offset+=30+nameBuf.length+packed.length;
  }
  const cd=Buffer.concat(centrals),end=Buffer.alloc(22);end.writeUInt32LE(0x06054b50,0);
  end.writeUInt16LE(Object.keys(files).length,8);end.writeUInt16LE(Object.keys(files).length,10);end.writeUInt32LE(cd.length,12);end.writeUInt32LE(offset,16);
  return Buffer.concat([...locals,cd,end]);
}

export const LESSON=`Ang Pilipinas ay isang kapuluan sa Timog-Silangang Asya. The Philippines is an archipelago of more than seven thousand islands.
Luzon is the largest island group and Manila is the capital city. Visayas is the central island group, known for Cebu and Iloilo.
Mindanao is the southern island group and Davao is one of its biggest cities. The Philippine flag has a sun with eight rays.
The eight rays stand for the first provinces that revolted against Spain. José Rizal is the national hero of the Philippines.
Andres Bonifacio founded the Katipunan in 1892 to fight for independence. Independence from Spain was declared on June 12, 1898.`;
