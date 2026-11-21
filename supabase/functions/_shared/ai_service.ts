// The one AI service every EduLearn feature calls: generateQuiz, summarizeLesson, checkAnswer,
// classInsights. Switch providers with AI_PROVIDER (gemini | claude | mock) — no other code changes.
// Keys come only from Edge Function secrets (supabase secrets set …), never from client apps.
// Without a key the mock provider runs, so the app, demos and tests work offline and for free.
// Privacy rule: callers pass lesson text and anonymous aggregates only — never student names.
import {normalizeItems,quizJsonSchema,type QuizItem,type QuizRequest} from './ai_schema.ts';

type Env=(name:string)=>string|undefined;
export type ProviderName='gemini'|'claude'|'mock';
export class AiError extends Error {constructor(public code:string,message:string){super(message);}}

export interface LessonDraft {
  title:string; summary:string; objectives:string[]; keyTerms:{term:string,definition:string}[];
  sections:{heading:string,body:string}[];
}
export interface AnswerCheck {correct:boolean; confidence:number; rationale:string}
export interface ClassStats {
  className:string; students:number; activeLast7Days:number; inactive:{label:string,daysIdle:number|null}[];
  weakTopics:{topic:string,accuracy:number,attempts:number}[]; missedItems:{question:string,missRate:number}[];
  averageXp:number;
}
export interface ClassInsight {summary:string; highlights:string[]; recommendations:string[]}

export function aiConfig(env:Env=name=>Deno.env.get(name)) {
  const requested=(env('AI_PROVIDER')??'').toLowerCase();
  const gemini=env('GEMINI_API_KEY'),claude=env('ANTHROPIC_API_KEY');
  let provider:ProviderName='mock';
  if(requested==='claude'&&claude)provider='claude';
  else if(requested==='gemini'&&gemini)provider='gemini';
  else if(!requested&&gemini)provider='gemini';
  const int=(name:string,fallback:number,max:number)=>{const n=Number(env(name));return Number.isInteger(n)&&n>0?Math.min(n,max):fallback;};
  return {
    provider,requested:requested||'auto',
    model:provider==='gemini'?env('GEMINI_MODEL')||'gemini-3.5-flash-lite':provider==='claude'?env('CLAUDE_MODEL')||'claude-haiku-5-5':'mock-v1',
    perTeacherDaily:int('AI_DAILY_LIMIT_PER_TEACHER',10,500),schoolDaily:int('AI_SCHOOL_DAILY_LIMIT',200,10000),
    maxItems:int('AI_MAX_ITEMS',30,30),maxInputChars:int('AI_MAX_INPUT_CHARS',24000,60000),
    keys:{gemini,claude},
  };
}
export type AiConfig=ReturnType<typeof aiConfig>;

// ---------------------------------------------------------------- public API
export async function generateQuiz(config:AiConfig,request:QuizRequest):Promise<QuizItem[]> {
  const items=config.provider==='mock'?mockQuiz(request):normalizeItems(await callJson(config,{
    system:'You write accurate quiz items for Filipino elementary and junior high school learners. Use only facts stated in the lesson text when one is given. Keep language simple and age-appropriate. Each explanation is one or two sentences that tell the learner why the answer is correct.',
    user:quizPrompt(request),schema:quizJsonSchema,maxTokens:16000,task:'quiz'}),request);
  if(!items.length)throw new AiError('empty_result','The AI did not return usable questions. Try again or adjust the settings.');
  return items.slice(0,request.count);
}

export async function summarizeLesson(config:AiConfig,text:string,hint=''):Promise<LessonDraft> {
  if(config.provider==='mock')return mockLesson(text,hint);
  const raw=await callJson(config,{
    system:'You turn a teacher\'s lesson text into a structured lesson draft for elementary learners. Use only the given text.',
    user:`Lesson file name: ${hint||'(none)'}\n\nCreate: a short title, a 2-4 sentence summary, 3-5 learning objectives that start with a verb, up to 8 key terms with one-line definitions, and split the lesson into 2-6 sections with a heading and the original content of that section (lightly cleaned, not rewritten).\n\nLESSON TEXT:\n${text}`,
    schema:lessonJsonSchema,maxTokens:16000,task:'lesson'}) as Partial<LessonDraft>;
  return normalizeLesson(raw,text,hint);
}

export async function checkAnswer(config:AiConfig,input:{question:string,expected:string,acceptable?:string[],response:string}):Promise<AnswerCheck> {
  const exact=sameAnswer(input.response,[input.expected,...(input.acceptable??[])]);
  if(exact)return {correct:true,confidence:1,rationale:'Matches the answer key.'};
  if(config.provider==='mock')return mockCheck(input);
  const raw=await callJson(config,{
    system:'You grade short identification answers for elementary learners. Accept answers that mean the same thing as the key: spelling slips, Filipino/English equivalents, missing articles, or a fuller name of the same person/place. Reject answers that name something different. Report your confidence from 0 to 1.',
    user:`Question: ${input.question}\nAnswer key: ${input.expected}\nAlso accepted: ${(input.acceptable??[]).join('; ')||'(none)'}\nLearner answer: ${input.response}`,
    schema:checkJsonSchema,maxTokens:2000,task:'grade'}) as Partial<AnswerCheck>;
  const confidence=Math.max(0,Math.min(1,Number(raw.confidence)));
  return {correct:raw.correct===true,confidence:Number.isFinite(confidence)?confidence:0,rationale:String(raw.rationale??'').slice(0,500)};
}

export async function classInsights(config:AiConfig,stats:ClassStats):Promise<ClassInsight> {
  if(config.provider==='mock')return mockInsights(stats);
  const raw=await callJson(config,{
    system:'You help a teacher read their class data. Be concrete and kind. Base every statement on the numbers given; do not invent data. Learners are identified only by labels such as "Learner 3".',
    user:`Write a weekly summary (3-5 sentences), up to 5 highlights and up to 5 concrete next steps for this class.\n\nDATA:\n${JSON.stringify(stats)}`,
    schema:insightJsonSchema,maxTokens:4000,task:'insight'}) as Partial<ClassInsight>;
  return {summary:String(raw.summary??'').slice(0,2000),
    highlights:(Array.isArray(raw.highlights)?raw.highlights:[]).map(String).slice(0,5),
    recommendations:(Array.isArray(raw.recommendations)?raw.recommendations:[]).map(String).slice(0,5)};
}

// ---------------------------------------------------------------- prompts and schemas
function quizPrompt(r:QuizRequest) {
  const mix=r.types.map(t=>({multipleChoice:'multiple choice (4 choices, one correct)',trueFalse:'true/false',identification:'identification (a short word or name answer; list close acceptable variants)'})[t]).join(', ');
  return `Write exactly ${r.count} quiz items.\nQuestion types to use (spread evenly): ${mix}.\nDifficulty: ${r.difficulty==='mixed'?'a mix of easy, medium and hard':r.difficulty}.\n`+
    `For multiple choice give "choices" and the 0-based "correctIndex". For true/false give "correctIndex" 0 for True or 1 for False. For identification give "answer" and optional "acceptable" variants.\n`+
    `Give each item a short "topic" tag (2-4 words) and a short "explanation".\n`+
    (r.avoid?.length?`Do not repeat these existing questions:\n- ${r.avoid.join('\n- ')}\n`:'')+
    (r.sourceText.trim()?`\nLESSON TEXT:\n${r.sourceText}`:`\nTOPIC: ${r.topic}`);
}
const lessonJsonSchema={type:'object',properties:{title:{type:'string'},summary:{type:'string'},
  objectives:{type:'array',items:{type:'string'}},
  keyTerms:{type:'array',items:{type:'object',properties:{term:{type:'string'},definition:{type:'string'}},required:['term','definition']}},
  sections:{type:'array',items:{type:'object',properties:{heading:{type:'string'},body:{type:'string'}},required:['heading','body']}}},
  required:['title','summary','objectives','keyTerms','sections']};
const checkJsonSchema={type:'object',properties:{correct:{type:'boolean'},confidence:{type:'number'},rationale:{type:'string'}},
  required:['correct','confidence','rationale']};
const insightJsonSchema={type:'object',properties:{summary:{type:'string'},highlights:{type:'array',items:{type:'string'}},
  recommendations:{type:'array',items:{type:'string'}}},required:['summary','highlights','recommendations']};

// ---------------------------------------------------------------- providers
interface JsonCall {system:string; user:string; schema:Record<string,unknown>; maxTokens:number; task:string}
async function callJson(config:AiConfig,call:JsonCall):Promise<unknown> {
  try {
    return config.provider==='claude'?await callClaude(config,call):await callGemini(config,call);
  } catch(error) {
    if(error instanceof AiError)throw error;
    console.error('ai provider failed',{provider:config.provider,task:call.task,name:(error as Error)?.name});
    throw new AiError('provider_unavailable','The AI service is unavailable right now. Please try again in a minute.');
  }
}

async function callGemini(config:AiConfig,call:JsonCall):Promise<unknown> {
  const url=`https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(config.model)}:generateContent`;
  const body=(schema:boolean)=>JSON.stringify({
    systemInstruction:{parts:[{text:call.system}]},
    contents:[{role:'user',parts:[{text:schema?call.user:`${call.user}\n\nReply with JSON only, matching this JSON Schema:\n${JSON.stringify(call.schema)}`}]}],
    generationConfig:{responseMimeType:'application/json',maxOutputTokens:call.maxTokens,...(schema?{responseJsonSchema:call.schema}:{})},
  });
  const send=(schema:boolean)=>fetch(url,{method:'POST',headers:{'Content-Type':'application/json','x-goog-api-key':config.keys.gemini!},
    body:body(schema),signal:AbortSignal.timeout(90000)});
  let res=await send(true);
  // Older model versions reject responseJsonSchema: fall back to schema-in-prompt plus our own validation.
  if(res.status===400)res=await send(false);
  if(res.status===429)throw new AiError('provider_rate_limited','The AI provider is busy (rate limit). Please wait a minute and try again.');
  if(!res.ok)throw new AiError('provider_unavailable',`The AI service returned an error (${res.status}).`);
  const data=await res.json();
  const candidate=data?.candidates?.[0];
  if(!candidate||['SAFETY','PROHIBITED_CONTENT','BLOCKLIST'].includes(candidate.finishReason))
    throw new AiError('refused','The AI declined this request. Try different lesson text.');
  const text=(candidate.content?.parts??[]).map((p:{text?:string})=>p.text??'').join('');
  return parseJson(text);
}

async function callClaude(config:AiConfig,call:JsonCall):Promise<unknown> {
  // Official SDK, loaded only when Claude is the selected provider.
  const {default:Anthropic}=await import('npm:@anthropic-ai/sdk@1.12.0');
  const {zodOutputFormat}=await import('npm:@anthropic-ai/sdk@1.12.0/helpers/zod');
  const {z}=await import('npm:zod@4.6.7');
  const client=new Anthropic({apiKey:config.keys.claude,timeout:120000,maxRetries:2});
  const response=await client.messages.parse({
    model:config.model,max_tokens:call.maxTokens,system:call.system,
    messages:[{role:'user',content:call.user}],
    output_config:{format:zodOutputFormat(zodFromJson(z,call.schema))},
  });
  if(response.stop_reason==='refusal')throw new AiError('refused','The AI declined this request. Try different lesson text.');
  if(response.stop_reason==='max_tokens')throw new AiError('too_long','The answer was too long. Ask for fewer items.');
  if(!response.parsed_output)throw new AiError('empty_result','The AI did not return usable output. Please try again.');
  return response.parsed_output;
}

// Builds the equivalent zod schema from our JSON schema so both providers share one definition.
// deno-lint-ignore no-explicit-any
function zodFromJson(z:any,s:any):any {
  if(s.type==='object'){
    const req=new Set(s.required??[]);
    return z.object(Object.fromEntries(Object.entries(s.properties).map(([k,v])=>{const t=zodFromJson(z,v);return [k,req.has(k)?t:t.optional()];})));
  }
  if(s.type==='array')return z.array(zodFromJson(z,s.items));
  if(s.type==='string')return s.enum?z.enum(s.enum):z.string();
  if(s.type==='integer')return z.number().int();
  if(s.type==='number')return z.number();
  if(s.type==='boolean')return z.boolean();
  return z.unknown();
}

function parseJson(text:string):unknown {
  const trimmed=text.trim().replace(/^```(?:json)?\s*/i,'').replace(/```\s*$/,'');
  try{return JSON.parse(trimmed);}catch{throw new AiError('empty_result','The AI returned an unreadable answer. Please try again.');}
}

// ---------------------------------------------------------------- answer matching (shared)
export const normalizeAnswer=(s:string)=>s.normalize('NFKD').replace(/[̀-ͯ]/g,'').toLowerCase()
  .replace(/\b(the|a|an|si|ang|ng)\b/g,' ').replace(/[^a-z0-9ñ ]/g,' ').replace(/\s+/g,' ').trim();
export const sameAnswer=(response:string,keys:string[])=>{const r=normalizeAnswer(response);return !!r&&keys.some(k=>normalizeAnswer(k)===r);};
export function similarity(a:string,b:string) {
  const x=normalizeAnswer(a),y=normalizeAnswer(b);if(!x||!y)return 0;
  const d=Array.from({length:x.length+1},(_,i)=>[i,...Array(y.length).fill(0)]);
  for(let j=1;j<=y.length;j++)d[0][j]=j;
  for(let i=1;i<=x.length;i++)for(let j=1;j<=y.length;j++)
    d[i][j]=Math.min(d[i-1][j]+1,d[i][j-1]+1,d[i-1][j-1]+(x[i-1]===y[j-1]?0:1));
  return 1-d[x.length][y.length]/Math.max(x.length,y.length);
}

// ---------------------------------------------------------------- mock provider (offline, deterministic)
const STOP=new Set('the and for are was were with that this from have has had not but they their them his her its into about which when what where who whom will would can could should there these those than then also been being very more most such only other some many each ang mga ng sa na at ay si ni para kay nang'.split(' '));
const sentencesOf=(text:string)=>text.replace(/\s+/g,' ').split(/(?<=[.!?])\s+/).map(s=>s.trim())
  .filter(s=>s.length>=25&&s.length<=300&&/[a-z]/i.test(s));
const wordsOf=(s:string)=>(s.match(/[A-Za-zÀ-ÿñÑ][A-Za-zÀ-ÿñÑ'-]{3,}/g)??[]).filter(w=>!STOP.has(w.toLowerCase()));
function keyword(sentence:string){return wordsOf(sentence).sort((a,b)=>(/^[A-Z]/.test(b)?1:0)-(/^[A-Z]/.test(a)?1:0)||b.length-a.length)[0];}
const hash=(s:string)=>{let h=2166136261;for(const c of s)h=Math.imul(h^c.charCodeAt(0),16777619);return h>>>0;};

export function mockQuiz(r:QuizRequest):QuizItem[] {
  const text=r.sourceText.trim()||`${r.topic}. ${r.topic} is the topic of this lesson. Learners study ${r.topic} in class. ${r.topic} connects to daily life in the Philippines.`;
  const sentences=sentencesOf(text);const pool=[...new Set(sentences.flatMap(wordsOf))];
  const avoid=new Set((r.avoid??[]).map(q=>q.toLowerCase()));
  const items:QuizItem[]=[];const levels:QuizItem['difficulty'][]=['easy','medium','hard'];
  const topic=(r.topic||wordsOf(text).slice(0,2).join(' ')||'Lesson').slice(0,40);
  for(let i=0;items.length<r.count&&i<sentences.length*3+r.count;i++) {
    const s=sentences[i%Math.max(1,sentences.length)]??text;const word=keyword(s);if(!word)continue;
    const type=r.types[items.length%r.types.length];
    const difficulty=r.difficulty==='mixed'?levels[items.length%3]:r.difficulty;
    const blank=s.replace(new RegExp(`\\b${word}\\b`),'_____');
    const seed=hash(s+i);const explanation=`The lesson says: "${s.slice(0,180)}"`;
    let item:QuizItem;
    if(type==='identification')item={type,question:`Fill in the blank: ${blank}`,answer:word,acceptable:[],explanation,topic,difficulty,points:1};
    else if(type==='trueFalse'){
      const swap=pool.find(w=>w!==word&&w.length>3&&hash(w+seed)%3===0);
      const isTrue=!swap||seed%2===0;
      item={type,question:`True or false: ${isTrue?s:s.replace(new RegExp(`\\b${word}\\b`),swap!)}`,choices:['True','False'],correctIndex:isTrue?0:1,
        explanation:isTrue?explanation:`False. ${explanation}`,topic,difficulty,points:1};
    } else {
      const distractors=pool.filter(w=>w.toLowerCase()!==word.toLowerCase()).sort((a,b)=>hash(a+seed)-hash(b+seed)).slice(0,3);
      while(distractors.length<3)distractors.push(['None of these','All of these','Not stated'][distractors.length]);
      const at=seed%4;const choices=[...distractors];choices.splice(at,0,word);
      item={type,question:`Which word completes the sentence? ${blank}`,choices,correctIndex:at,explanation,topic,difficulty,points:1};
    }
    if(avoid.has(item.question.toLowerCase())||items.some(x=>x.question===item.question))continue;
    items.push(item);
  }
  return normalizeItems(items,r);
}

export function mockLesson(text:string,hint:string):LessonDraft {
  const sentences=sentencesOf(text);const words=wordsOf(text);
  const counts=new Map<string,number>();for(const w of words)counts.set(w,(counts.get(w)??0)+1);
  const terms=[...counts.entries()].sort((a,b)=>b[1]-a[1]||b[0].length-a[0].length).slice(0,6).map(([w])=>w);
  const title=(hint.replace(/\.[a-z0-9]+$/i,'').replace(/[_-]+/g,' ').trim()||sentences[0]?.split(/[,.:;]/)[0]||'Lesson').slice(0,80);
  const paragraphs=text.split(/\n\s*\n/).map(p=>p.trim()).filter(Boolean);
  const chunks=paragraphs.length>=2?paragraphs:sentences.reduce<string[][]>((acc,s,i)=>{(acc[Math.floor(i/4)]??=[]).push(s);return acc;},[]).map(c=>c.join(' '));
  return normalizeLesson({title,summary:sentences.slice(0,3).join(' '),
    objectives:terms.slice(0,3).map(t=>`Explain what the lesson says about ${t}.`),
    keyTerms:terms.map(t=>({term:t,definition:(sentences.find(s=>s.includes(t))??'').slice(0,160)})),
    sections:chunks.slice(0,6).map((body,i)=>({heading:`Part ${i+1}: ${keyword(body)??'Lesson'}`,body}))},text,hint);
}
function normalizeLesson(raw:Partial<LessonDraft>,text:string,hint:string):LessonDraft {
  const str=(v:unknown,max:number)=>typeof v==='string'?v.trim().slice(0,max):'';
  const sections=(Array.isArray(raw.sections)?raw.sections:[]).map(s=>({heading:str(s?.heading,120),body:str(s?.body,20000)})).filter(s=>s.heading&&s.body).slice(0,8);
  return {title:str(raw.title,200)||hint||'Untitled lesson',summary:str(raw.summary,2000),
    objectives:(Array.isArray(raw.objectives)?raw.objectives:[]).map(o=>str(o,300)).filter(Boolean).slice(0,6),
    keyTerms:(Array.isArray(raw.keyTerms)?raw.keyTerms:[]).map(k=>({term:str(k?.term,80),definition:str(k?.definition,300)})).filter(k=>k.term).slice(0,10),
    sections:sections.length?sections:[{heading:'Lesson',body:text.slice(0,20000)}]};
}
function mockCheck(input:{expected:string,acceptable?:string[],response:string}):AnswerCheck {
  const best=Math.max(...[input.expected,...(input.acceptable??[])].map(k=>similarity(input.response,k)));
  if(best>=0.85)return {correct:true,confidence:Number(best.toFixed(2)),rationale:'Very close to the answer key (likely a spelling slip).'};
  if(best>=0.6)return {correct:true,confidence:Number((best-0.2).toFixed(2)),rationale:'Partly matches the answer key; the teacher should confirm.'};
  return {correct:false,confidence:Number((1-best).toFixed(2)),rationale:'Does not match the answer key.'};
}
function mockInsights(s:ClassStats):ClassInsight {
  const weak=s.weakTopics.filter(t=>t.accuracy<0.6);
  return {
    summary:`${s.className}: ${s.activeLast7Days} of ${s.students} learners played in the last 7 days. Average game XP is ${Math.round(s.averageXp)}.`+
      (weak.length?` The weakest topic is "${weak[0].topic}" at ${Math.round(weak[0].accuracy*100)}% correct.`:' No topic is below 60% correct.')+
      (s.inactive.length?` ${s.inactive.length} learner(s) need a nudge to play again.`:''),
    highlights:[...weak.slice(0,3).map(t=>`${t.topic}: ${Math.round(t.accuracy*100)}% correct over ${t.attempts} answers`),
      ...s.missedItems.slice(0,2).map(m=>`Most missed: "${m.question.slice(0,80)}" (${Math.round(m.missRate*100)}% missed)`)],
    recommendations:[...(weak.length?[`Review "${weak[0].topic}" and assign a short remedial quiz.`]:[]),
      ...(s.inactive.length?[`Check in with ${s.inactive.slice(0,3).map(i=>i.label).join(', ')}.`]:[]),'Celebrate learners who completed new quest days this week.'],
  };
}
