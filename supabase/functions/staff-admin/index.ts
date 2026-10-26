import {createClient} from 'npm:@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({message:'Sign in first.'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error}=await server.auth.getUser(bearer.slice(7));if(error||!user)return reply({message:'Sign in first.'},401);
  const {data:caller}=await server.from('profiles').select().eq('user_id',user.id).maybeSingle();
  if(user.app_metadata.role!=='admin'||!caller?.active||!(caller.role==='admin'||caller.admin===true))return reply({message:'Active administrator required.'},403);
  const resetLink=async(email:string)=>{
    const {data,error}=await server.auth.admin.generateLink({type:'recovery',email,options:{redirectTo:Deno.env.get('EDULEARN_TEACHER_URL')}});
    if(error)throw Error('Could not generate a password link. Retry from the Teachers page.');
    return data.properties.action_link;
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
      return reply({uid:data.user.id,resetLink:await resetLink(email)});
    }
    if(body.action==='teacherPasswordLink'||body.action==='setTeacherStatus') {
      const {data:target}=await server.from('profiles').select().eq('user_id',body.uid).eq('role','teacher').maybeSingle();
      if(!target)return reply({message:'Teacher not found.'},404);
      if(body.action==='teacherPasswordLink') {
        if(!target.active)return reply({message:'Re-enable this teacher before issuing a password link.'},400);
        return reply({resetLink:await resetLink(target.email)});
      }
      const {error:statusError}=await server.rpc('server_set_teacher_status',{actor:user.id,target_user:target.user_id,disabled:body.disabled===true});
      if(statusError)return reply({message:statusError.code==='22023'?statusError.message:'Administrator access changed.'},403);
      const {error:authError}=await server.auth.admin.updateUserById(target.user_id,{ban_duration:body.disabled===true?'876000h':'none'});
      if(authError)return reply({message:'Class access was updated, but the sign-in change needs a retry.'},503);
      return reply({ok:true});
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
    return reply({message:error instanceof Error&&error.message.startsWith('Could not generate')?error.message:'Could not complete staff management. Please retry.'},503);
  }
});
