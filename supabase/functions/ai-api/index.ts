// AI drafting endpoint for teachers. Every result is saved as a draft; publishing is a separate,
// teacher-only RPC (publish_ai_quiz). Model calls happen only here, with server-side secrets.
import {createClient} from 'npm:@supabase/supabase-js@2';
import {aiConfig,AiError,generateQuiz} from '../_shared/ai_service.ts';
import {parseSettings,type QuizItem} from '../_shared/ai_schema.ts';
import {extractText,ExtractError,kindOf} from '../_shared/extract_text.ts';

const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const fail=(error:string,message:string,status:number)=>reply({error,message},status);
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({error:'method_not_allowed'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({error:'unauthenticated'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error:authError}=await server.auth.getUser(bearer.slice(7));
  if(authError||!user)return reply({error:'unauthenticated'},401);
  if(user.app_metadata?.role!=='teacher')return fail('permission_denied','Only teachers can use AI drafting.',403);
  const config=aiConfig();
  let body:Record<string,unknown>;
  try{body=await request.json();}catch{return reply({error:'invalid_request'},400);}
  if(!body||typeof body!=='object'||Array.isArray(body))return reply({error:'invalid_request'},400);

  // Ownership is re-checked server-side for every call: active teacher, active class they own.
  async function ownsClass(classId:unknown) {
    if(typeof classId!=='string'||!UUID.test(classId))return false;
    const {data:cls}=await server.from('classes').select('id,status').eq('id',classId).eq('teacher_id',user!.id).maybeSingle();
    if(!cls||cls.status!=='active')return false;
    const {data:profile}=await server.from('profiles').select('active,role').eq('user_id',user!.id).maybeSingle();
    return profile?.active===true&&profile?.role==='teacher';
  }
  async function reserve(kind:string) {
    const {data,error}=await server.rpc('server_ai_reserve',{actor:user!.id,usage_kind:kind,per_user:config.perTeacherDaily,per_school:config.schoolDaily});
    if(error)throw new AiError('unavailable','Could not check today\'s AI allowance. Please try again.');
    if(data?.error==='daily_limit')throw new AiError('daily_limit',`You have used all ${data.limit} AI generations for today. The allowance resets at midnight.`);
    if(data?.error==='school_daily_limit')throw new AiError('school_daily_limit','The school\'s AI allowance for today is used up. Please try again tomorrow.');
    return data as {used:number,limit:number,remaining:number};
  }
  const release=()=>server.rpc('server_ai_release',{actor:user!.id});
  const status=(code:string)=>({daily_limit:429,school_daily_limit:429,provider_rate_limited:429,refused:422,no_text:422,
    empty_result:502,too_long:422,provider_unavailable:502,invalid_file:400,encrypted_pdf:400,unavailable:503} as Record<string,number>)[code]??400;

  try {
    if(body.action==='config') {
      // Today's usage is read by the client with the ai_usage_today RPC; nothing is reserved here.
      return reply({provider:config.provider,model:config.model,mock:config.provider==='mock',dailyLimit:config.perTeacherDaily,maxItems:config.maxItems});
    }

    if(body.action==='generateQuiz') {
      if(!await ownsClass(body.classId))return fail('permission_denied','Choose one of your active classes.',403);
      const settings=parseSettings(body,config.maxItems);
      if(!settings.ok)return fail(settings.error,'Choose 1–30 items, at least one question type and a difficulty.',400);
      const source=(body.source??{}) as Record<string,unknown>;
      let text='',topic='',meta:Record<string,unknown>;
      if(source.kind==='topic') {
        topic=String(source.topic??'').replace(/\s+/g,' ').trim();
        if(topic.length<3||topic.length>200)return fail('invalid_topic','Type a topic of 3 to 200 characters.',400);
        meta={kind:'topic',topic};
      } else if(source.kind==='text') {
        text=String(source.text??'').trim();
        if(text.length<80)return fail('no_text','Paste at least a paragraph of lesson text (80+ characters), or type a topic instead.',422);
        meta={kind:'text',chars:text.length};
      } else if(source.kind==='file') {
        const kind=kindOf(String(source.contentType??''),String(source.fileName??''));
        if(!kind)return fail('invalid_file','Upload a PDF, DOCX or TXT file. PowerPoint files are not supported yet — save the slides as PDF first.',400);
        if(typeof source.base64!=='string'||source.base64.length>13981016)return fail('invalid_file','Choose a file up to 10 MB.',400);
        let bytes:Uint8Array;try{bytes=Uint8Array.from(atob(source.base64),c=>c.charCodeAt(0));}catch{return fail('invalid_file','The file could not be read.',400);}
        const extracted=await extractText(bytes,kind);
        text=extracted.text;meta={kind,name:String(source.fileName??'').slice(0,200),chars:text.length,pages:extracted.pages};
      } else return fail('invalid_source','Upload a file, paste lesson text, or type a topic.',400);
      let notice:string|undefined;
      if(text.length>config.maxInputChars) {
        notice=`This lesson is long, so the quiz was drafted from its first ${config.maxInputChars.toLocaleString('en-US')} characters (about ${Math.round(config.maxInputChars/text.length*100)}%). Split the file to cover the rest.`;
        text=text.slice(0,config.maxInputChars);
      }
      const usage=await reserve('quiz');
      let items:QuizItem[];
      try{items=await generateQuiz(config,{sourceText:text,topic,count:settings.count,types:settings.types,difficulty:settings.difficulty});}
      catch(error){await release();throw error;}
      if(items.length<settings.count)notice=[notice,`The AI drafted ${items.length} of ${settings.count} items from this material.`].filter(Boolean).join(' ');
      const title=String(body.title??'').trim().slice(0,200)||(meta.name?`Quiz: ${String(meta.name).replace(/\.[a-z0-9]+$/i,'')}`:`Quiz: ${topic||'Lesson'}`);
      const {data:draft,error}=await server.from('ai_quiz_drafts').insert({class_id:body.classId,teacher_id:user.id,title:title.slice(0,200),
        source:meta,settings:{count:settings.count,types:settings.types,difficulty:settings.difficulty},items,source_text:text||topic,
        provider:`${config.provider}:${config.model}`}).select('id,title,items,source,settings,provider,status,created_at').single();
      if(error){await release();throw new AiError('unavailable','The draft could not be saved. Please try again.');}
      return reply({draft,notice,usage});
    }

    if(body.action==='regenerateItem') {
      if(typeof body.draftId!=='string'||!UUID.test(body.draftId))return reply({error:'invalid_request'},400);
      const {data:draft}=await server.from('ai_quiz_drafts').select('*').eq('id',body.draftId).eq('teacher_id',user.id).maybeSingle();
      if(!draft||!await ownsClass(draft.class_id))return fail('permission_denied','Draft not found.',403);
      if(draft.status!=='draft')return fail('not_draft','This quiz was already published.',409);
      const items=Array.isArray(body.items)?body.items as QuizItem[]:draft.items as QuizItem[];
      const index=Number(body.index);
      if(!Number.isInteger(index)||index<0||index>=items.length)return reply({error:'invalid_index'},400);
      const current=items[index];
      const type=['multipleChoice','trueFalse','identification'].includes(String(body.type))?body.type as QuizItem['type']:current.type;
      const usage=await reserve('item');
      let fresh:QuizItem[];
      try{fresh=await generateQuiz(config,{sourceText:draft.source?.kind==='topic'?'':draft.source_text,topic:draft.source?.topic,
        count:1,types:[type],difficulty:current.difficulty,avoid:items.map(i=>i.question).slice(0,30)});}
      catch(error){await release();throw error;}
      return reply({item:fresh[0],index,usage});
    }
    return reply({error:'invalid_action'},400);
  } catch(error) {
    if(error instanceof AiError||error instanceof ExtractError)return fail(error.code,error.message,status(error.code));
    console.error('ai-api failed',{name:(error as Error)?.name});
    return fail('unavailable','Something went wrong. Please try again.',503);
  }
});
