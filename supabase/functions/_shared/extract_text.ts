// Lesson text extraction for AI drafting: PDF (PDF.js via unpdf, its serverless build), DOCX
// (Mammoth) and plain text. Libraries load lazily so tests can inject them.
export type SourceKind='pdf'|'docx'|'text';
export class ExtractError extends Error {constructor(public code:string,message:string){super(message);}}
export interface Loaders {
  // deno-lint-ignore no-explicit-any
  pdf:()=>Promise<any>; docx:()=>Promise<any>;
}
export const defaultLoaders:Loaders={pdf:()=>import('npm:unpdf@2.2.1'),docx:()=>import('npm:mammoth@1.13.0')};
export const MAX_FILE_BYTES=10*1024*1024;
const DOCX='application/vnd.openxmlformats-officedocument.wordprocessingml.document';

export function kindOf(contentType:string,fileName=''):SourceKind|null {
  const ext=fileName.toLowerCase().split('.').pop();
  if(contentType==='application/pdf'||ext==='pdf')return 'pdf';
  if(contentType===DOCX||ext==='docx')return 'docx';
  if(contentType==='text/plain'||ext==='txt')return 'text';
  return null;
}

/** Text that a model can actually use: letters, not page furniture. */
export const readableLength=(text:string)=>(text.match(/[A-Za-zÀ-ÿñÑ]/g)??[]).length;

export async function extractText(bytes:Uint8Array,kind:SourceKind,loaders:Loaders=defaultLoaders):Promise<{text:string,pages?:number}> {
  if(!bytes.length||bytes.length>MAX_FILE_BYTES)throw new ExtractError('invalid_file','Choose a PDF, DOCX or TXT file up to 10 MB.');
  let text='';let pages:number|undefined;
  if(kind==='pdf') {
    const head=new TextDecoder().decode(bytes.subarray(0,5));
    if(head!=='%PDF-')throw new ExtractError('invalid_file','This file is not a valid PDF.');
    const {getDocumentProxy,extractText:pdfText}=await loaders.pdf();
    try {
      // Untrusted input: never let PDF.js evaluate embedded code.
      const pdf=await getDocumentProxy(new Uint8Array(bytes),{isEvalSupported:false,disableFontFace:true});
      pages=pdf.numPages;
      const result=await pdfText(pdf,{mergePages:true});
      text=Array.isArray(result.text)?result.text.join('\n'):String(result.text??'');
    } catch(error) {
      const name=(error as Error)?.name??'';
      if(/password/i.test(name)||/password/i.test((error as Error)?.message??''))
        throw new ExtractError('encrypted_pdf','This PDF is password-protected. Remove the password and upload it again.');
      throw new ExtractError('invalid_file','This PDF could not be read. Try saving it again as PDF.');
    }
  } else if(kind==='docx') {
    if(bytes[0]!==0x50||bytes[1]!==0x4b)throw new ExtractError('invalid_file','This file is not a valid DOCX document.');
    const mammoth=(await loaders.docx()).default??await loaders.docx();
    try {
      const {Buffer}=await import('node:buffer');
      const result=await mammoth.extractRawText({buffer:Buffer.from(bytes)});
      text=String(result.value??'');
    } catch {throw new ExtractError('invalid_file','This DOCX file could not be read. Try saving it again in Word.');}
  } else {
    try{text=new TextDecoder('utf-8',{fatal:true}).decode(bytes);}
    catch{throw new ExtractError('invalid_file','Text files must be saved as UTF-8.');}
  }
  text=text.replace(/\r\n?/g,'\n').replace(/[ \t ]+/g,' ').replace(/\n{3,}/g,'\n\n').trim();
  if(readableLength(text)<80) {
    throw new ExtractError('no_text',kind==='pdf'
      ?'This PDF has no readable text — it looks like a scanned image. Upload a PDF with selectable text, a DOCX file, or paste the lesson text instead.'
      :'This file has too little text to build a quiz from. Add more lesson content or paste the text instead.');
  }
  return {text,pages};
}
