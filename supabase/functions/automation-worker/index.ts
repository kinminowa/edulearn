// Weekly automation, called by pg_cron/pg_net with a shared secret (never by browsers):
//   weekly_summaries — an AI summary draft for every active class, for the teacher to approve.
// School reports themselves are built in SQL by cron (private.scheduled_school_reports).
import {createClient} from 'npm:@supabase/supabase-js@2';
import {aiConfig} from '../_shared/ai_service.ts';
import {mondayOf,summarizeClass} from '../_shared/insights.ts';

const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
const sameSecret=(a:string,b:string)=>{
  if(!a||!b||a.length!==b.length)return false;
  let diff=0;for(let i=0;i<a.length;i++)diff|=a.charCodeAt(i)^b.charCodeAt(i);return diff===0;
};

Deno.serve(async request=>{
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  if(!sameSecret(request.headers.get('x-edulearn-dispatch')??'',Deno.env.get('EDULEARN_AUTOMATION_SECRET')??''))return reply({message:'Not allowed.'},401);
  let body:{job?:string};try{body=await request.json();}catch{body={};}
  if(body.job!=='weekly_summaries')return reply({message:'Unknown job.'},400);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const config=aiConfig();
  const {data:due,error}=await server.rpc('server_classes_due_summary');
  if(error)return reply({message:'Could not list classes.'},500);
  const result={classes:0,created:0,skipped:0,failed:0};
  for(const {classId,teacherId} of (Array.isArray(due)?due:[]).slice(0,100) as {classId:string,teacherId:string}[]) {
    result.classes++;
    const {data:stats}=await server.rpc('server_class_insights',{class_id:classId});
    if(!stats||!stats.students){result.skipped++;continue;}
    const {data:allowed}=await server.rpc('server_ai_reserve',{actor:teacherId,usage_kind:'report',per_user:20,per_school:config.schoolDaily});
    if(!allowed||allowed.error){result.skipped++;continue;}
    try {
      const insight=await summarizeClass(config,stats);
      const {error:saveError}=await server.from('ai_class_summaries').insert({class_id:classId,week_start:mondayOf(),insight,stats,
        generated_by:'schedule',provider:`${config.provider}:${config.model}`});
      if(saveError)throw saveError;
      result.created++;
    } catch {
      await server.rpc('server_ai_release',{actor:teacherId,usage_kind:'report'});result.failed++;
    }
  }
  return reply(result);
});
