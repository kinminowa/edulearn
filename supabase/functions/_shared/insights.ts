// Turns the teacher's class insights into anonymous aggregates for the AI. Names and IDs never
// leave the database: inactive learners become "Learner 1", "Learner 2"… in the prompt.
import {type AiConfig,type ClassInsight,type ClassStats,classInsights} from './ai_service.ts';

// deno-lint-ignore no-explicit-any
type Raw=Record<string,any>;
export function anonymize(raw:Raw):ClassStats {
  const inactive=(Array.isArray(raw.inactive)?raw.inactive:[]) as Raw[];
  return {
    className:String(raw.className??'Class'),students:Number(raw.students)||0,activeLast7Days:Number(raw.activeLast7Days)||0,
    averageXp:Number(raw.averageXp)||0,
    inactive:inactive.map((l,i)=>({label:`Learner ${i+1}`,daysIdle:l.daysIdle==null?null:Number(l.daysIdle)})),
    weakTopics:((raw.weakTopics??[]) as Raw[]).map(t=>({topic:String(t.topic),accuracy:Number(t.accuracy),attempts:Number(t.attempts)})),
    missedItems:((raw.missedItems??[]) as Raw[]).map(m=>({question:String(m.question??'').slice(0,300),missRate:Number(m.missRate)})),
  };
}

/** Maps "Learner N" back to names for the teacher's own screen (never sent anywhere). */
export function relabel(insight:ClassInsight,raw:Raw):ClassInsight {
  const names=((raw.inactive??[]) as Raw[]).map(l=>String(l.name??''));
  const swap=(s:string)=>s.replace(/Learner (\d+)/g,(m,n)=>names[Number(n)-1]||m);
  return {summary:swap(insight.summary),highlights:insight.highlights.map(swap),recommendations:insight.recommendations.map(swap)};
}

export const mondayOf=(d=new Date())=>{
  const manila=new Date(d.getTime()+8*3600e3);const day=(manila.getUTCDay()+6)%7;
  manila.setUTCDate(manila.getUTCDate()-day);return manila.toISOString().slice(0,10);
};

export async function summarizeClass(config:AiConfig,raw:Raw) {
  const insight=await classInsights(config,anonymize(raw));
  return relabel(insight,raw);
}
