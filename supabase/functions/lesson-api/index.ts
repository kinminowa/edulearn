import {createClient} from 'npm:@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const base64=(bytes:Uint8Array)=>{let result='';for(let i=0;i<bytes.length;i+=32768)result+=String.fromCharCode(...bytes.subarray(i,i+32768));return btoa(result);};
Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({error:'method_not_allowed'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({error:'unauthenticated'},401);
  const url=Deno.env.get('SUPABASE_URL')!,key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const server=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error}=await server.auth.getUser(bearer.slice(7));if(error||!user)return reply({error:'unauthenticated'},401);
  const scoped=createClient(url,Deno.env.get('SUPABASE_ANON_KEY')!,{global:{headers:{Authorization:bearer}},auth:{persistSession:false,autoRefreshToken:false}});
  try {
    let body;
    try {body=await request.json();} catch {return reply({error:'invalid_request'},400);}
    if(!body||typeof body!=='object'||Array.isArray(body))return reply({error:'invalid_request'},400);
    if(body.action==='read') {
      const {data:lesson,error}=await scoped.rpc('get_lesson_for_read',{lesson_id:body.lessonId});
      if(error)return reply({error:'permission_denied'},403);
      if(!lesson.storagePath)return reply({base64:base64(new TextEncoder().encode(lesson.body??'')),contentType:lesson.contentType});
      const {data:file,error:fileError}=await server.storage.from('lesson-sources').download(lesson.storagePath);
      if(fileError||!file)return reply({error:'file_unavailable'},404);
      return reply({base64:base64(new Uint8Array(await file.arrayBuffer())),contentType:lesson.contentType});
    }
    if(body.action!=='upload')return reply({error:'invalid_action'},400);
    if(!['text/plain','application/pdf'].includes(body.contentType)||typeof body.base64!=='string'||body.base64.length>13981016)return reply({error:'invalid_file'},400);
    let bytes:Uint8Array;try{bytes=Uint8Array.from(atob(body.base64),c=>c.charCodeAt(0));}catch{return reply({error:'invalid_file'},400);}
    if(!bytes.length||bytes.length>10485760)return reply({error:'invalid_file'},400);
    if(body.contentType==='application/pdf') {
      const head=new TextDecoder().decode(bytes.subarray(0,5)),tail=new TextDecoder().decode(bytes.subarray(Math.max(0,bytes.length-1024)));
      if(head!=='%PDF-'||!tail.includes('%%EOF'))return reply({error:'invalid_pdf'},400);
    } else {try{new TextDecoder('utf-8',{fatal:true}).decode(bytes);}catch{return reply({error:'invalid_text'},400);}}
    const params={actor:user.id,class_id:body.classId,title:body.title,content_type:body.contentType};
    const {data:lesson,error:draftError}=await server.rpc('server_file_lesson',params);
    if(draftError)return reply({error:'permission_denied'},403);
    // A failed upload or publish must not leave an unpublishable draft behind. Only this
    // request's still-unverified draft is removed; a published lesson is never touched.
    const discardDraft=async()=>{try{await server.from('lessons').delete().eq('id',lesson.lessonId).eq('status','draft').is('file_verified_at',null);}catch{/* best effort */}};
    const {error:uploadError}=await server.storage.from('lesson-sources').upload(lesson.storagePath,bytes,{contentType:body.contentType,upsert:false});
    if(uploadError){await discardDraft();return reply({error:'upload_failed'},503);}
    const {error:publishError}=await server.rpc('server_file_lesson',{...params,lesson_id:lesson.lessonId,publish:true});
    if(publishError){await server.storage.from('lesson-sources').remove([lesson.storagePath]);await discardDraft();return reply({error:'permission_denied'},403);}
    return reply({lessonId:lesson.lessonId});
  } catch {return reply({error:'unavailable'},503);}
});
