import {createClient} from 'npm:@supabase/supabase-js@2';
import nodemailer from 'npm:nodemailer@6.9.16';
// #4 email channel. The database scheduler (pg_cron + pg_net) calls this once a minute when
// student notifications are waiting in the outbox. Each row is claimed before sending and
// finished afterwards, so a retry never sends the same alert twice. In-app alerts do not
// depend on this function: they exist as soon as the classwork is published.
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
const escapeHtml=(value:string)=>value.replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]!));
const sameSecret=(a:string,b:string)=>{
  if(!a||!b||a.length!==b.length)return false;
  let diff=0;for(let i=0;i<a.length;i++)diff|=a.charCodeAt(i)^b.charCodeAt(i);return diff===0;
};
type Claimed={id:string;recipient:string;attempt:number;kind:string;title:string;body:string;workId:string|null;
  studentName:string;subject:string;className:string;school:string};
const lead:Record<string,string>={new_quiz:'Your teacher posted a new quiz.',new_activity:'Your teacher posted a new activity.',
  new_game:'Your teacher assigned a new game.',due_soon:'This is due within 24 hours and you have not turned it in yet.',
  reminder:'Your teacher sent you a reminder.'};
function composeEmail(item:Claimed){
  const intro=lead[item.kind]??'You have a new EduLearn notification.';
  const subject=`${item.title} · ${item.subject}`.slice(0,180);
  const text=[`Hi ${item.studentName},`,'',intro,'',item.title,item.body,'',
    `Open the EduLearn app and go to ${item.className} (${item.subject}) to see it.`,'',`${item.school} · EduLearn`].join('\n');
  const html=`<p>Hi ${escapeHtml(item.studentName)},</p><p>${escapeHtml(intro)}</p>`+
    `<p><strong>${escapeHtml(item.title)}</strong><br>${escapeHtml(item.body)}</p>`+
    `<p>Open the EduLearn app and go to ${escapeHtml(item.className)} (${escapeHtml(item.subject)}) to see it.</p>`+
    `<p style="color:#666">${escapeHtml(item.school)} · EduLearn</p>`;
  return {subject,text,html};
}
Deno.serve(async request=>{
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  const expected=Deno.env.get('EDULEARN_DISPATCH_SECRET')??'';
  if(!sameSecret(request.headers.get('x-edulearn-dispatch')??'',expected))return reply({message:'Not allowed.'},401);
  const user=Deno.env.get('EDULEARN_SMTP_USER'),pass=Deno.env.get('EDULEARN_SMTP_PASS');
  // Without mail settings nothing is claimed: alerts stay queued and in-app alerts still work.
  if(!user||!pass)return reply({configured:false,sent:0},503);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data,error}=await server.rpc('server_claim_notification_emails',{max_count:20});
  if(error)return reply({message:'Could not read the outbox.'},500);
  const items=(Array.isArray(data)?data:[]) as Claimed[];
  if(!items.length)return reply({configured:true,sent:0,failed:0});
  const transport=nodemailer.createTransport({host:Deno.env.get('EDULEARN_SMTP_HOST')||'smtp.gmail.com',port:465,secure:true,
    auth:{user,pass},connectionTimeout:15000,greetingTimeout:10000,socketTimeout:20000});
  const from=Deno.env.get('EDULEARN_SMTP_FROM')||`EduLearn <${user}>`;
  let sent=0,failed=0;
  for(const item of items){
    let delivered=false,problem='';
    try{
      const message=composeEmail(item);
      await transport.sendMail({from,to:item.recipient,subject:message.subject,text:message.text,html:message.html,
        messageId:`<${item.id}@notify.edulearn>`});
      delivered=true;sent++;
    }catch(e){problem=String((e as {code?:string;responseCode?:number})?.responseCode??(e as {code?:string})?.code??'send_failed');failed++;}
    await server.rpc('server_finish_notification_email',{notification_id:item.id,delivered,error:problem});
  }
  try{transport.close();}catch{/* best effort */}
  return reply({configured:true,sent,failed});
});
