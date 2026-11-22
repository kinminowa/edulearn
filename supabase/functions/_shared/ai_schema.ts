// Shared shape of AI-drafted quiz items. Every provider's output passes through normalizeItems,
// so a malformed or partial model response never reaches a teacher's draft.
export type QuestionType='multipleChoice'|'trueFalse'|'identification';
export type Difficulty='easy'|'medium'|'hard';
export interface QuizItem {
  type:QuestionType; question:string; choices?:string[]; correctIndex?:number;
  answer?:string; acceptable?:string[]; explanation:string; topic:string; difficulty:Difficulty; points:number;
}
export interface QuizRequest {
  sourceText:string; topic?:string; count:number; types:QuestionType[]; difficulty:Difficulty|'mixed';
  avoid?:string[];
}
export const QUESTION_TYPES:QuestionType[]=['multipleChoice','trueFalse','identification'];
export const DIFFICULTIES:Difficulty[]=['easy','medium','hard'];

// JSON Schema used to constrain model output (Gemini responseSchema / Claude structured output).
export const quizJsonSchema={
  type:'object',
  properties:{items:{type:'array',items:{type:'object',properties:{
    type:{type:'string',enum:QUESTION_TYPES},
    question:{type:'string'},
    choices:{type:'array',items:{type:'string'}},
    correctIndex:{type:'integer'},
    answer:{type:'string'},
    acceptable:{type:'array',items:{type:'string'}},
    explanation:{type:'string'},
    topic:{type:'string'},
    difficulty:{type:'string',enum:DIFFICULTIES},
  },required:['type','question','explanation','topic','difficulty']}}},
  required:['items'],
};

const clean=(v:unknown,max:number)=>typeof v==='string'?v.replace(/\s+/g,' ').trim().slice(0,max):'';

/** Returns only items that are complete and internally consistent; never throws on bad input. */
export function normalizeItems(raw:unknown,request:Pick<QuizRequest,'types'|'difficulty'>):QuizItem[] {
  const list=Array.isArray(raw)?raw:Array.isArray((raw as {items?:unknown})?.items)?(raw as {items:unknown[]}).items:[];
  const out:QuizItem[]=[];const seen=new Set<string>();
  for(const entry of list) {
    if(!entry||typeof entry!=='object')continue;
    const e=entry as Record<string,unknown>;
    const type=e.type as QuestionType;
    if(!QUESTION_TYPES.includes(type)||!request.types.includes(type))continue;
    const question=clean(e.question,2000);
    if(question.length<5||seen.has(question.toLowerCase()))continue;
    const difficulty=DIFFICULTIES.includes(e.difficulty as Difficulty)?e.difficulty as Difficulty
      :request.difficulty==='mixed'?'medium':request.difficulty;
    const base={question,explanation:clean(e.explanation,1000),topic:clean(e.topic,120)||'General',difficulty,points:1};
    if(type==='identification') {
      const answer=clean(e.answer,200);if(!answer)continue;
      const acceptable=Array.isArray(e.acceptable)?[...new Set(e.acceptable.map(a=>clean(a,200)).filter(a=>a&&a.toLowerCase()!==answer.toLowerCase()))].slice(0,5):[];
      out.push({type,...base,answer,acceptable});
    } else {
      let choices=type==='trueFalse'?['True','False']:Array.isArray(e.choices)?e.choices.map(c=>clean(c,300)).filter(Boolean):[];
      let correct=Number(e.correctIndex);
      if(type==='trueFalse'&&typeof e.answer==='string'&&!Number.isInteger(correct))correct=/^t/i.test(e.answer)?0:1;
      if(type==='multipleChoice') {
        // De-duplicate choices while keeping the correct one pointed at the right text.
        const correctText=choices[correct];
        choices=[...new Set(choices)].slice(0,6);correct=correctText===undefined?-1:choices.indexOf(correctText);
        if(choices.length<3)continue;
      }
      if(!Number.isInteger(correct)||correct<0||correct>=choices.length)continue;
      out.push({type,...base,choices,correctIndex:correct});
    }
    seen.add(question.toLowerCase());
  }
  return out;
}

/** Validates the teacher-facing generation settings coming from the browser. */
export function parseSettings(body:Record<string,unknown>,maxItems:number):
  {ok:true,count:number,types:QuestionType[],difficulty:Difficulty|'mixed'}|{ok:false,error:string} {
  const count=Number(body.count);
  if(!Number.isInteger(count)||count<1||count>maxItems)return {ok:false,error:'invalid_count'};
  const types=Array.isArray(body.types)?[...new Set(body.types)].filter(t=>QUESTION_TYPES.includes(t as QuestionType)) as QuestionType[]:[];
  if(!types.length)return {ok:false,error:'invalid_types'};
  const difficulty=body.difficulty==='mixed'||DIFFICULTIES.includes(body.difficulty as Difficulty)?body.difficulty as Difficulty|'mixed':null;
  if(!difficulty)return {ok:false,error:'invalid_difficulty'};
  return {ok:true,count,types,difficulty};
}
