// AI drafting endpoint for teachers. Every result is saved as a draft; publishing is a separate,
// teacher-only RPC (publish_ai_quiz / publish_ai_lesson). Model calls happen only here and in the
// grading/automation workers, with server-side secrets.
import {createClient} from 'npm:@supabase/supabase-js@2';
import {aiConfig,AiError,generateQuiz,summarizeLesson} from '../_shared/ai_service.ts';
import {parseSettings,type QuizItem} from '../_shared/ai_schema.ts';
import {extractText,ExtractError,kindOf} from '../_shared/extract_text.ts';
import {gradeClaimed,type Claimed} from '../_shared/grading.ts';
import {mondayOf,summarizeClass} from '../_shared/insights.ts';

const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const fail=(error:string,message:string,status:number)=>reply({error,message},status);
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
class Refusal extends Error {constructor(public code:string,message:string,public status:number){super(message);}}

Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({error:'method_not_allowed'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({error:'unauthenticated'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error:authError}=await server.auth.getUser(bearer.slice(7));
  if(authError||!user)return reply({error:'unauthenticated'},401);
  // Same rule as private.is_teacher(): an active teacher profile, signed in with a teacher or
  // admin token. A teacher who is also an administrator carries role 'admin' in the token.
  const jwtRole=user.app_metadata?.role;
  const {data:me}=jwtRole==='teacher'||jwtRole==='admin'
    ?await server.from('profiles').select('active,role').eq('user_id',user.id).maybeSingle():{data:null};
  if(me?.active!==true||me?.role!=='teacher')return fail('permission_denied','Only teachers can use AI drafting.',403);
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
  const release=(kind='quiz')=>server.rpc('server_ai_release',{actor:user!.id,usage_kind:kind});
  const status=(code:string)=>({daily_limit:429,school_daily_limit:429,provider_rate_limited:429,refused:422,no_text:422,
    empty_result:502,too_long:422,provider_unavailable:502,invalid_file:400,encrypted_pdf:400,unavailable:503} as Record<string,number>)[code]??400;

  /** Lesson material from a file, pasted text, a topic, or a saved AI lesson draft (no re-upload). */
  async function readSource(source:Record<string,unknown>,{allowTopic}:{allowTopic:boolean}) {
    let text='',topic='',meta:Record<string,unknown>;
    if(source.kind==='topic'&&allowTopic) {
      topic=String(source.topic??'').replace(/\s+/g,' ').trim();
      if(topic.length<3||topic.length>200)throw new Refusal('invalid_topic','Type a topic of 3 to 200 characters.',400);
      meta={kind:'topic',topic};
    } else if(source.kind==='text') {
      text=String(source.text??'').trim();
      if(text.length<80)throw new Refusal('no_text','Paste at least a paragraph of lesson text (80+ characters).',422);
      meta={kind:'text',chars:text.length};
    } else if(source.kind==='file') {
      const kind=kindOf(String(source.contentType??''),String(source.fileName??''));
      if(!kind)throw new Refusal('invalid_file','Upload a PDF, DOCX or TXT file. PowerPoint files are not supported yet — save the slides as PDF first.',400);
      if(typeof source.base64!=='string'||source.base64.length>13981016)throw new Refusal('invalid_file','Choose a file up to 10 MB.',400);
      let bytes:Uint8Array;try{bytes=Uint8Array.from(atob(source.base64),c=>c.charCodeAt(0));}catch{throw new Refusal('invalid_file','The file could not be read.',400);}
      const extracted=await extractText(bytes,kind);
      text=extracted.text;meta={kind,name:String(source.fileName??'').slice(0,200),chars:text.length,pages:extracted.pages};
    } else if(source.kind==='lessonDraft') {
      if(typeof source.draftId!=='string'||!UUID.test(source.draftId))throw new Refusal('invalid_source','Choose a lesson draft.',400);
      const {data:lesson}=await server.from('ai_lesson_drafts').select('id,class_id,source_text,source,draft').eq('id',source.draftId).eq('teacher_id',user!.id).maybeSingle();
      if(!lesson||!await ownsClass(lesson.class_id))throw new Refusal('permission_denied','Lesson draft not found.',403);
      text=lesson.source_text;meta={kind:'lessonDraft',lessonDraftId:lesson.id,name:lesson.draft?.title??lesson.source?.name,chars:text.length};
    } else throw new Refusal('invalid_source','Upload a file, paste lesson text, or type a topic.',400);
    let notice:string|undefined;
    if(text.length>config.maxInputChars) {
      notice=`This lesson is long, so the AI read its first ${config.maxInputChars.toLocaleString('en-US')} characters (about ${Math.round(config.maxInputChars/text.length*100)}%). Split the file to cover the rest.`;
      text=text.slice(0,config.maxInputChars);
    }
    return {text,topic,meta,notice};
  }

  try {
    if(body.action==='config') {
      // Today's usage is read by the client with the ai_usage_today RPC; nothing is reserved here.
      return reply({provider:config.provider,model:config.model,mock:config.provider==='mock',dailyLimit:config.perTeacherDaily,maxItems:config.maxItems});
    }

    if(body.action==='generateQuiz') {
      const settings=parseSettings(body,config.maxItems);
      if(!settings.ok)return fail(settings.error,'Choose 1–30 items, at least one question type and a difficulty.',400);
      const source=(body.source??{}) as Record<string,unknown>;
      if(source.kind!=='lessonDraft'&&!await ownsClass(body.classId))return fail('permission_denied','Choose one of your active classes.',403);
      const {text,topic,meta,notice:cut}=await readSource(source,{allowTopic:true});
      let notice=cut;
      const classId=source.kind==='lessonDraft'?(await server.from('ai_lesson_drafts').select('class_id').eq('id',source.draftId).maybeSingle()).data?.class_id:body.classId;
      const usage=await reserve('quiz');
      let items:QuizItem[];
      try{items=await generateQuiz(config,{sourceText:text,topic,count:settings.count,types:settings.types,difficulty:settings.difficulty});}
      catch(error){await release();throw error;}
      if(items.length<settings.count)notice=[notice,`The AI drafted ${items.length} of ${settings.count} items from this material.`].filter(Boolean).join(' ');
      const title=String(body.title??'').trim().slice(0,200)||(meta.name?`Quiz: ${String(meta.name).replace(/\.[a-z0-9]+$/i,'')}`:`Quiz: ${topic||'Lesson'}`);
      const {data:draft,error}=await server.from('ai_quiz_drafts').insert({class_id:classId,teacher_id:user.id,title:title.slice(0,200),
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
      catch(error){await release('item');throw error;}
      return reply({item:fresh[0],index,usage});
    }

    // Smart lesson upload: one upload gives a reviewed lesson draft, and its text feeds quizzes.
    if(body.action==='draftLesson') {
      if(!await ownsClass(body.classId))return fail('permission_denied','Choose one of your active classes.',403);
      const {text,meta,notice}=await readSource((body.source??{}) as Record<string,unknown>,{allowTopic:false});
      const usage=await reserve('lesson');
      let lesson;
      try{lesson=await summarizeLesson(config,text,String(meta.name??''));}
      catch(error){await release('lesson');throw error;}
      const {data:draft,error}=await server.from('ai_lesson_drafts').insert({class_id:body.classId,teacher_id:user.id,draft:lesson,
        source:meta,source_text:text,provider:`${config.provider}:${config.model}`}).select('id,draft,source,status,created_at').single();
      if(error){await release('lesson');throw new AiError('unavailable','The lesson draft could not be saved. Please try again.');}
      return reply({draft,notice,usage});
    }

    // Teacher-triggered check of queued identification answers for one class.
    if(body.action==='gradePending') {
      if(!await ownsClass(body.classId))return fail('permission_denied','Choose one of your active classes.',403);
      const {data,error}=await server.rpc('server_claim_answer_reviews',{max_count:20,only_class:body.classId});
      if(error)throw new AiError('unavailable','Could not read the answers waiting for a check.');
      const claimed=(Array.isArray(data)?data:[]) as Claimed[];
      return reply({claimed:claimed.length,...await gradeClaimed(server,config,claimed)});
    }
    // Weekly class summary on demand: real stats, anonymised for the AI, saved as a draft.
    if(body.action==='classInsights') {
      if(!await ownsClass(body.classId))return fail('permission_denied','Choose one of your active classes.',403);
      const {data:stats,error}=await server.rpc('server_class_insights',{class_id:body.classId});
      if(error||!stats)throw new AiError('unavailable','Could not read class data.');
      if(!stats.students)return fail('no_students','Add students to this class first.',422);
      const usage=await reserve('insight');
      let insight;
      try{insight=await summarizeClass(config,stats);}
      catch(error){await release('insight');throw error;}
      const {data:summary,error:saveError}=await server.from('ai_class_summaries').insert({class_id:body.classId,week_start:mondayOf(),
        insight,stats,generated_by:'teacher',provider:`${config.provider}:${config.model}`}).select('id,insight,status,created_at,week_start').single();
      if(saveError){await release('insight');throw new AiError('unavailable','The summary could not be saved. Please try again.');}
      return reply({summary,usage});
    }
    return reply({error:'invalid_action'},400);
  } catch(error) {
    if(error instanceof Refusal)return fail(error.code,error.message,error.status);
    if(error instanceof AiError||error instanceof ExtractError)return fail(error.code,error.message,status(error.code));
    console.error('ai-api failed',{name:(error as Error)?.name});
    return fail('unavailable','Something went wrong. Please try again.',503);
  }
});
