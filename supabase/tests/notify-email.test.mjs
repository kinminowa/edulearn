import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {transform} from 'esbuild';

// notify-email with a stand-in outbox and mailer: claim → send → finish, never twice.
async function harness({env={},failFor=[],items}={}) {
  let serve;const calls=[],mail=[];
  const outbox=items??[{id:'n1',recipient:'qa+n-001@example.test',attempt:1,kind:'new_activity',title:'New activity: Water <cycle>',
    body:'Science · Due Wed, 18 Nov, 11:59 PM (Philippine time)',workId:'w1',studentName:'Synthetic Ana',subject:'Science',
    className:'Grade 5 - Notify A',school:'EduLearn School'},
    {id:'n2',recipient:'qa+n-002@example.test',attempt:1,kind:'due_soon',title:'Due soon: Lab',body:'Science · Due …',workId:'w2',
    studentName:'Synthetic Ben',subject:'Science',className:'Grade 5 - Notify A',school:'EduLearn School'}];
  let claimed=false;
  const client={rpc:async(name,args)=>{calls.push({name,args});
    if(name==='server_claim_notification_emails'){const data=claimed?[]:outbox;claimed=true;return {data,error:null};}
    return {data:{updated:true},error:null};}};
  const nodemailer={createTransport:options=>({options,close(){},sendMail:async m=>{
    if(failFor.includes(m.to))throw Object.assign(Error('rejected'),{responseCode:550});mail.push(m);return {messageId:m.messageId};}})};
  const values={EDULEARN_DISPATCH_SECRET:'synthetic-dispatch',EDULEARN_SMTP_USER:'school@example.test',EDULEARN_SMTP_PASS:'app-password',
    SUPABASE_URL:'https://synthetic.invalid',SUPABASE_SERVICE_ROLE_KEY:'synthetic',...env};
  const source=(await readFile(new URL('../functions/notify-email/index.ts',import.meta.url),'utf8')).replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{Response,String,Error,Object,Array,JSON,Deno:{env:{get:k=>values[k]},serve:fn=>serve=fn},
    createClient:()=>client,nodemailer});
  const call=(secret='synthetic-dispatch',method='POST')=>serve(new Request('https://synthetic.invalid/notify-email',
    {method,headers:secret?{'x-edulearn-dispatch':secret}:{},...(method==='POST'?{body:'{}'}:{})}));
  return {calls,mail,call};
}

test('notify-email refuses callers without the dispatch secret and claims nothing',async()=>{
  for(const secret of [null,'wrong','synthetic-dispatcH']){
    const h=await harness();const r=await h.call(secret);
    assert.equal(r.status,401);assert.equal(h.calls.length,0);
  }
  const h=await harness();assert.equal((await h.call(undefined,'GET')).status,405);
});

test('notify-email leaves the outbox untouched until SMTP is configured',async()=>{
  const h=await harness({env:{EDULEARN_SMTP_PASS:''}});const r=await h.call();
  assert.equal(r.status,503);assert.deepEqual(await r.json(),{configured:false,sent:0});assert.equal(h.calls.length,0);
});

test('notify-email sends each claimed alert once over Gmail SMTPS and records the outcome',async()=>{
  const h=await harness({failFor:['qa+n-002@example.test']});const r=await h.call();
  assert.deepEqual(await r.json(),{configured:true,sent:1,failed:1});
  assert.equal(h.mail.length,1);
  const m=h.mail[0];
  assert.equal(m.to,'qa+n-001@example.test');
  assert.equal(m.from,'EduLearn <school@example.test>');
  assert.equal(m.subject,'New activity: Water <cycle> · Science');
  assert.equal(m.messageId,'<n1@notify.edulearn>','a stable id lets mail servers drop accidental repeats');
  assert.match(m.text,/Due Wed, 18 Nov, 11:59 PM \(Philippine time\)/);
  assert.ok(m.html.includes('Water &lt;cycle&gt;')&&!m.html.includes('<cycle>'),'HTML is escaped');
  const finished=h.calls.filter(c=>c.name==='server_finish_notification_email').map(c=>JSON.parse(JSON.stringify(c.args)));
  assert.deepEqual(finished,[{notification_id:'n1',delivered:true,error:''},{notification_id:'n2',delivered:false,error:'550'}]);
  // A second scheduler tick finds nothing claimable, so nothing is resent.
  await h.call();assert.equal(h.mail.length,1);
});
