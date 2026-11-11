import {createClient} from 'npm:@supabase/supabase-js@2';
import {createEngine,catalogForGrade,publicCatalog,migrateState,refreshSceneLayout} from '../_shared/engine.mjs';

const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info',
  'Access-Control-Allow-Methods':'POST,OPTIONS'};
const response=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
// Postgres jsonb stores object keys in its own order, so compare content with keys sorted.
const sameJson=(value:unknown)=>JSON.stringify(value,(_key,v)=>v&&typeof v==='object'&&!Array.isArray(v)
  ?Object.fromEntries(Object.keys(v).sort().map(k=>[k,(v as Record<string,unknown>)[k]])):v);
Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return response({error:'method_not_allowed'},405);
  const bearer=request.headers.get('authorization');
  if(!bearer?.startsWith('Bearer '))return response({error:'unauthenticated'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    {auth:{persistSession:false,autoRefreshToken:false}});
  try {
    const {data:{user},error:authError}=await server.auth.getUser(bearer.slice(7));
    if(authError||!user)return response({error:'unauthenticated'},401);
    let body;
    try { body=await request.json(); } catch { return response({error:'invalid_request'},400); }
    if(!body||typeof body!=='object'||Array.isArray(body))return response({error:'invalid_request'},400);
    const {action:method,data={}}=body;
    if(!data||typeof data!=='object'||Array.isArray(data))return response({error:'invalid_request'},400);
    if(method==='getStudentQuestTrack'&&Object.keys(data).length>0)return response({error:'invalid_request'},400);
    if(!['getStudentQuestTrack','studentAction'].includes(method))return response({error:'migration_pending'},400);
    if(method==='studentAction'&&(typeof data.actionId!=='string'||!/^[\w-]{1,128}$/.test(data.actionId)
      ||typeof data.action!=='string'||data.action.length>40||!data.payload||Array.isArray(data.payload)
      ||typeof data.payload!=='object'||JSON.stringify(data.payload).length>1024))return response({error:'invalid_action'},400);
    const requestHash=method==='studentAction'?Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',
      new TextEncoder().encode(JSON.stringify({action:data.action,payload:data.payload}))))).map(x=>x.toString(16).padStart(2,'0')).join(''):null;
    for(let retry=0;retry<3;retry++) {
      const {data:context,error}=await server.rpc('server_game_context',{actor:user.id,action_id:data.actionId??null});
      if(error){
        console.error('game context failed',{code:error.code});
        return response({error:error.code==='42501'?'permission_denied':'unavailable'},error.code==='42501'?403:503);
      }
      if(context.error)return response(context,429);
      if(context.receipt) {
        if(context.receipt.requestHash!==requestHash)return response({error:'action_id_reused'},409);
        return response({...context.receipt.result,state:context.state});
      }
      const baseline=catalogForGrade(context.gradeLevel);
      const sameTrack=context.catalog?.trackId===baseline.trackId&&context.state?.trackId===baseline.trackId;
      // Snapshots taken before any engine helper runs (they may update objects in place), so we can
      // tell whether the ~645 KB catalog or the state really changed (F-09 capacity).
      const storedCatalogJson=sameTrack?sameJson(context.catalog):null;
      const storedStateJson=context.state?sameJson(context.state):null;
      const archive=context.archives?.[baseline.trackId];
      const previousState=sameTrack?context.state:archive?.state??context.state;
      const catalog=refreshSceneLayout(sameTrack?context.catalog:archive?.catalog??baseline,baseline,previousState);
      let state=migrateState(previousState,catalog);
      let result:Record<string,unknown>;
      if(method==='getStudentQuestTrack') {
        if(!context.state&&!state.name)state.name=context.name;
        result={curriculum:publicCatalog(catalog),state,summary:createEngine(catalog).summarize(state)};
      } else {
        if(!sameTrack||data.payload._trackId!==catalog.trackId)return response({error:'track_changed'},409);
        const engine=createEngine(catalog);
        const dayId=['selectDay','arriveDay'].includes(data.action)?data.payload.id:state.journey?.currentDayId;
        const day=engine.days.find((d:{id:string})=>d.id===dayId);
        if(['selectDay','answerLearning','collectEvidence','useHint','completeDay','arriveDay'].includes(data.action)
          &&context.gates?.[day?.venue?.id]===true)return response({error:'chapter_locked'},403);
        try {
          result=engine.applyAction(state,data.action,data.payload);
        } catch (error) { return response({error:'action_unavailable',message:error instanceof Error?error.message:'This action is not available.'},400); }
        state=result.state;
        if(data.action==='answerLearning'&&result.correct===true) {
          result.explanation=engine.interactions.find((i:{id:string})=>i.id===data.payload.id)?.question.explanation;
        }
      }
      const catalogChanged=storedCatalogJson===null||sameJson(catalog)!==storedCatalogJson;
      // A quest-track read that changed nothing needs no write at all.
      if(method==='getStudentQuestTrack'&&!catalogChanged&&storedStateJson!==null&&sameJson(state)===storedStateJson)
        return response({...result,state});
      const {data:saved,error:saveError}=await server.rpc('server_commit_game',{actor:user.id,expected_revision:context.revision,
        state,catalog:catalogChanged?catalog:null,action_id:data.actionId??null,request_hash:requestHash,result});
      if(saveError){
        console.error('game commit failed',{code:saveError.code});
        return response({error:saveError.code==='42501'?'permission_denied':'unavailable'},saveError.code==='42501'?403:503);
      }
      if(saved.error==='revision_conflict')continue;
      if(saved.error)return response(saved,409);
      return response(saved);
    }
    return response({error:'revision_conflict'},409);
  } catch {
    return response({error:'unavailable'},503);
  }
});
