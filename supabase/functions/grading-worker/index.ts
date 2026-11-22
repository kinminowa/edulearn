// Background AI checking of identification answers. Called once a minute by pg_cron/pg_net
// (private.dispatch_answer_grading) with a shared secret — never by browsers. Each answer is
// claimed before checking, so overlapping runs never grade the same answer twice.
import {createClient} from 'npm:@supabase/supabase-js@2';
import {aiConfig} from '../_shared/ai_service.ts';
import {gradeClaimed,type Claimed} from '../_shared/grading.ts';

const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
export const sameSecret=(a:string,b:string)=>{
  if(!a||!b||a.length!==b.length)return false;
  let diff=0;for(let i=0;i<a.length;i++)diff|=a.charCodeAt(i)^b.charCodeAt(i);return diff===0;
};

Deno.serve(async request=>{
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  if(!sameSecret(request.headers.get('x-edulearn-dispatch')??'',Deno.env.get('EDULEARN_AUTOMATION_SECRET')??''))return reply({message:'Not allowed.'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data,error}=await server.rpc('server_claim_answer_reviews',{max_count:20,only_class:null});
  if(error)return reply({message:'Could not read the review queue.'},500);
  const claimed=(Array.isArray(data)?data:[]) as Claimed[];
  if(!claimed.length)return reply({claimed:0});
  return reply({claimed:claimed.length,...await gradeClaimed(server,aiConfig(),claimed)});
});
