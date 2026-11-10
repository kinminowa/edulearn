import {createClient} from 'npm:@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const BAN='876000h';
const pause=(ms:number)=>new Promise(resolve=>setTimeout(resolve,ms));
// Keeps work running after the response where the Edge runtime supports it.
const background=(work:Promise<unknown>)=>{try{(globalThis as {EdgeRuntime?:{waitUntil(p:Promise<unknown>):void}}).EdgeRuntime?.waitUntil(work);}catch{/* best effort */}};
Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({message:'Sign in first.'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error}=await server.auth.getUser(bearer.slice(7));if(error||!user)return reply({message:'Sign in first.'},401);
  const {data:caller}=await server.from('profiles').select().eq('user_id',user.id).maybeSingle();
  if(user.app_metadata.role!=='admin'||!caller?.active||!(caller.role==='admin'||caller.admin===true))return reply({message:'Active administrator required.'},403);
  // F-12: Supabase Auth emails the password-setup link straight to the teacher. The link is
  // never returned to the administrator, so it cannot be copied, stored or forwarded.
  const emailPasswordLink=async(email:string)=>{
    const {error}=await server.auth.resetPasswordForEmail(email,{redirectTo:Deno.env.get('EDULEARN_TEACHER_URL')});
    if(error)throw Error('Could not send the password email. Retry from the Teachers page.');
  };
  // F-01: the sign-in block is retried with backoff; the profile change (which already blocks all
  // classroom access on the server) is applied in the order that keeps a partial failure safe.
  const setSignIn=async(uid:string,blocked:boolean,attempts=3)=>{
    for(let i=0;i<attempts;i++){
      const {error}=await server.auth.admin.updateUserById(uid,{ban_duration:blocked?BAN:'none'});
      if(!error)return true;
      if(i<attempts-1)await pause(250*2**i);
    }
    return false;
  };
  const signInBlocked=async(uid:string)=>{
    const {data,error}=await server.auth.admin.getUserById(uid);
    if(error||!data?.user)return null;
    const until=(data.user as {banned_until?:string|null}).banned_until;
    return Boolean(until&&Date.parse(until)>Date.now());
  };
  try {
    let body;
    try {body=await request.json();} catch {return reply({message:'Invalid staff request.'},400);}
    if(!body||typeof body!=='object'||Array.isArray(body))return reply({message:'Invalid staff request.'},400);
    if(body.action==='setTeacherStatus'&&typeof body.disabled!=='boolean')return reply({message:'Choose whether to disable this teacher.'},400);
    if(body.action==='setAdminRole'&&typeof body.admin!=='boolean')return reply({message:'Choose whether to grant administrator access.'},400);
    if(body.action==='createTeacherAccount') {
      if(typeof body.displayName!=='string'||body.displayName.trim().length<1||body.displayName.trim().length>100||typeof body.email!=='string'
        ||body.email.length>254||!/^\S+@\S+\.\S+$/.test(body.email.trim()))return reply({message:'Enter a name and valid email.'},400);
      const email=body.email.trim().toLowerCase();
      const {data,error}=await server.auth.admin.createUser({email,email_confirm:true,password:crypto.randomUUID()+crypto.randomUUID(),
        app_metadata:{role:'teacher'},user_metadata:{display_name:body.displayName.trim()}});
      if(error||!data.user)return reply({message:'Could not create the account. Check whether the email is already registered.'},400);
      const {error:profileError}=await server.rpc('server_create_teacher_profile',{actor:user.id,target_user:data.user.id,display_name:body.displayName.trim(),email});
      if(profileError){await server.auth.admin.deleteUser(data.user.id);return reply({message:'Teacher provisioning failed. Retry after checking administrator access.'},503);}
      try {await emailPasswordLink(email);}
      catch {return reply({uid:data.user.id,emailed:false,message:'The account was created, but the password email could not be sent. Use "Email password link" on the Teachers page.'},202);}
      return reply({uid:data.user.id,emailed:true});
    }
    if(body.action==='teacherPasswordLink'||body.action==='emailTeacherPasswordLink'||body.action==='setTeacherStatus') {
      if(typeof body.uid!=='string'||!/^[0-9a-f-]{36}$/i.test(body.uid))return reply({message:'Teacher not found.'},404);
      const {data:target}=await server.from('profiles').select().eq('user_id',body.uid).eq('role','teacher').maybeSingle();
      if(!target)return reply({message:'Teacher not found.'},404);
      if(body.action!=='setTeacherStatus') {
        if(!target.active)return reply({message:'Re-enable this teacher before sending a password link.'},400);
        await emailPasswordLink(target.email);
        return reply({emailed:true});
      }
      const disable=body.disabled===true;
      const setProfile=async(disabled:boolean)=>(await server.rpc('server_set_teacher_status',{actor:user.id,target_user:target.user_id,disabled})).error;
      if(disable) {
        // 1. Block classroom access at once (authoritative, transactional).
        const statusError=await setProfile(true);
        if(statusError)return reply({message:statusError.code==='22023'?statusError.message:'Administrator access changed.'},403);
        // 2. Block new sign-ins; keep retrying in the background if the first attempts fail.
        if(!await setSignIn(target.user_id,true)) {
          background(setSignIn(target.user_id,true,6));
          return reply({ok:false,accessBlocked:true,signInBlocked:false,
            message:'Classroom access is already blocked. Blocking new sign-ins is still being retried. Use Disable again if this persists.'},503);
        }
      } else {
        // 1. Allow sign-in first; if that fails the teacher simply stays disabled.
        if(!await setSignIn(target.user_id,false))return reply({ok:false,accessBlocked:true,message:'The teacher is still disabled. Retry in a moment.'},503);
        // 2. Restore classroom access; on failure, put the sign-in block back so both layers agree.
        const statusError=await setProfile(false);
        if(statusError){await setSignIn(target.user_id,true);
          return reply({message:statusError.code==='22023'?statusError.message:'Administrator access changed.'},403);}
      }
      // 3. Read both layers back before reporting success.
      const {data:after}=await server.from('profiles').select('active').eq('user_id',target.user_id).maybeSingle();
      const blocked=await signInBlocked(target.user_id);
      const verified=after?.active===!disable&&blocked===disable;
      return reply({ok:verified,verified,accessBlocked:after?.active===false,signInBlocked:blocked},verified?200:503);
    }
    if(body.action==='setAdminRole') {
      if(typeof body.email!=='string')return reply({message:'Enter a staff email.'},400);
      const {data:target}=await server.from('profiles').select().eq('email',body.email.trim().toLowerCase()).maybeSingle();
      if(!target)return reply({message:'No staff account has this email. Add the teacher first.'},404);
      const {data,error:roleError}=await server.rpc('server_set_admin_role',{actor:user.id,target_user:target.user_id,make_admin:body.admin===true});
      if(roleError)return reply({message:roleError.code==='22023'?roleError.message:'Administrator access changed.'},400);
      return reply(data);
    }
    return reply({message:'Unknown staff action.'},400);
  } catch(error) {
    return reply({message:error instanceof Error&&error.message.startsWith('Could not send')?error.message:'Could not complete staff management. Please retry.'},503);
  }
});
