// AI checking of queued identification answers, shared by the scheduled grading-worker and the
// teacher's "Check answers now" button. Only question, key and response text are sent to the
// model — never a learner's name or ID. Confident verdicts apply automatically; everything else
// lands in the teacher's review queue.
import {type AiConfig,AiError,checkAnswer} from './ai_service.ts';

// deno-lint-ignore no-explicit-any
type Server=any;
export interface Claimed {id:string; question:string; expected:string; response:string; acceptable:string[]; teacherId:string}

export function gradingThreshold(env:(n:string)=>string|undefined=n=>Deno.env.get(n)) {
  const t=Number(env('AI_GRADE_CONFIDENCE'));return Number.isFinite(t)&&t>0.5&&t<=1?t:0.85;
}

export async function gradeClaimed(server:Server,config:AiConfig,claimed:Claimed[],threshold=gradingThreshold()) {
  const result={checked:0,autoAccepted:0,autoRejected:0,needsReview:0,deferred:0};
  // One usage reservation per teacher per batch (its own 'grade' counter + the school cap).
  const allowed=new Map<string,boolean>();
  const perTeacher=Number(Deno.env.get('AI_GRADE_DAILY_LIMIT'))||500;
  for(const item of claimed) {
    if(!allowed.has(item.teacherId)) {
      const {data}=await server.rpc('server_ai_reserve',{actor:item.teacherId,usage_kind:'grade',per_user:perTeacher,per_school:config.schoolDaily});
      allowed.set(item.teacherId,!!data&&!data.error);
    }
    if(!allowed.get(item.teacherId)){await server.rpc('server_fail_answer_review',{review_id:item.id});result.deferred++;continue;}
    try {
      const verdict=await checkAnswer(config,{question:item.question,expected:item.expected,acceptable:item.acceptable??[],response:item.response});
      const {data}=await server.rpc('server_finish_answer_review',{review_id:item.id,ai_correct:verdict.correct,
        confidence:verdict.confidence,rationale:verdict.rationale,threshold});
      result.checked++;
      if(data?.status==='auto_accepted')result.autoAccepted++;
      else if(data?.status==='auto_rejected')result.autoRejected++;
      else if(data?.status==='needs_review')result.needsReview++;
    } catch(error) {
      if(!(error instanceof AiError))console.error('grading failed',{name:(error as Error)?.name});
      await server.rpc('server_fail_answer_review',{review_id:item.id});result.deferred++;
    }
  }
  return result;
}
