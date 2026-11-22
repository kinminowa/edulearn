import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

// Real Postgres RLS/RPC execution, with minimal Supabase Auth schema stubs.
// Hosted Auth, HTTP gateway, Realtime and Storage still need separate integration tests.
const db = new PGlite({ extensions: { pgcrypto } });
const ids = Object.fromEntries(['admin', 'teacher', 'otherTeacher', 'student', 'otherStudent', 'recovery', 'unapproved']
  .map(name => [name, randomUUID()]));
let classId, otherClassId, studentId, code;
async function query(sql, values = []) { return (await db.query(sql, values)).rows; }
async function rpc(name, args) {
  const placeholders = args.map((_, i) => `$${i + 1}`).join(',');
  return (await query(`select public.${name}(${placeholders}) as value`, args))[0].value;
}
async function asUser(name, body, role = 'authenticated', claimRole) {
  if(name)await query('insert into auth.sessions(id,user_id) values($1,$1) on conflict do nothing',[ids[name]]);
  const claims = name ? {sub: ids[name], session_id: ids[name], role, app_metadata: {role: claimRole ??
    (name === 'admin' ? 'admin' : name.includes('Teacher') || name === 'teacher' ? 'teacher' : 'student')}} : {};
  if (!name) claims.role = role;
  await query("select set_config('request.jwt.claims', $1, false)", [JSON.stringify(claims)]);
  await db.exec(`set role ${role}`);
  try { return await body(); }
  finally { await db.exec('reset role'); }
}
const denied = promise => assert.rejects(promise, error => {
  assert.equal(error.code, '42501', error.message); return true;
});

before(async () => {
  await db.exec(`
    create role anon;
    create role authenticated;
    create role service_role bypassrls;
    create role authenticator;
    create schema auth;
    create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as
      $$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as
      $$select (auth.jwt()->>'sub')::uuid$$;
    create function auth.role() returns text language sql stable as
      $$select auth.jwt()->>'role'$$;
    grant usage on schema auth to anon, authenticated;
    grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;
  `);
  const migrations = new URL('../migrations/', import.meta.url);
  for (const filename of (await readdir(migrations)).filter(f => f.endsWith('.sql')).sort()) {
    await db.exec(await readFile(new URL(filename,migrations), 'utf8'));
  }
  for (const [name, id] of Object.entries(ids)) {
    await query('insert into auth.users(id) values ($1)', [id]);
    if (['admin', 'teacher', 'otherTeacher'].includes(name)) {
      await query('update auth.users set raw_app_meta_data=$1 where id=$2',[{role:name==='admin'?'admin':'teacher'},id]);
      await query('insert into public.profiles(user_id, role, active, display_name) values ($1,$2,true,$3)',
        [id, name === 'admin' ? 'admin' : 'teacher', `Synthetic ${name}`]);
    }
  }
});

test('staff administration is server-only and live admin/profile records govern grants and revocation',async()=>{
  ids.newStaff=randomUUID();await query('insert into auth.users(id,email,raw_app_meta_data) values ($1,$2,$3)',[ids.newStaff,'new-staff@example.test',{role:'teacher'}]);
  await asUser('admin',()=>denied(rpc('server_create_teacher_profile',[ids.admin,ids.newStaff,'New Staff','new-staff@example.test'])));
  await asUser(null,()=>rpc('server_create_teacher_profile',[ids.admin,ids.newStaff,'New Staff','new-staff@example.test']),'service_role');
  await asUser(null,()=>rpc('server_set_admin_role',[ids.admin,ids.newStaff,true]),'service_role');
  await asUser('newStaff',async()=>assert.equal((await query('select private.is_admin() as value'))[0].value,true),'authenticated','admin');
  await asUser(null,()=>rpc('server_set_admin_role',[ids.admin,ids.newStaff,false]),'service_role');
  await asUser('newStaff',async()=>assert.equal((await query('select private.is_admin() as value'))[0].value,false),'authenticated','admin');
  await query('update public.profiles set active=false where user_id=$1',[ids.admin]);
  await asUser(null,()=>denied(rpc('server_set_admin_role',[ids.admin,ids.newStaff,true])),'service_role');
  await query('update public.profiles set active=true where user_id=$1',[ids.admin]);
  await assert.rejects(asUser(null,()=>rpc('server_set_admin_role',[ids.admin,ids.admin,false]),'service_role'),e=>e.code==='22023');
});

test('first-admin provisioning is service-role only, email-bound, idempotent and preserves existing staff records', async()=>{
  const newAdmin=randomUUID(), teacher=randomUUID(), student=randomUUID();
  await query("insert into auth.users(id,email,email_confirmed_at,raw_app_meta_data) values($1,'principal@example.test',now(),'{}')",[newAdmin]);
  await asUser(null,()=>denied(rpc('server_provision_school_admin',[newAdmin,'principal@example.test','Principal'])),'anon');
  await asUser(null,()=>denied(rpc('server_provision_school_admin',[newAdmin,'principal@example.test','Principal'])),'authenticated');
  const result=await asUser(null,()=>rpc('server_provision_school_admin',[newAdmin,'principal@example.test','Principal']),'service_role');
  assert.deepEqual(result,{userId:newAdmin,profileRole:'admin',admin:true});
  await asUser(null,()=>rpc('server_provision_school_admin',[newAdmin,'principal@example.test','Changed Name']),'service_role');
  assert.deepEqual((await query('select role,admin,active,display_name,email from public.profiles where user_id=$1',[newAdmin]))[0],
    {role:'admin',admin:true,active:true,display_name:'Principal',email:'principal@example.test'});
  assert.equal((await query('select raw_app_meta_data->>\'role\' as role from auth.users where id=$1',[newAdmin]))[0].role,'admin');

  await query("insert into auth.users(id,email,email_confirmed_at,raw_app_meta_data) values($1,'teacher@example.test',now(),'{\"role\":\"teacher\"}')",[teacher]);
  await query("insert into public.profiles(user_id,role,active,display_name,email) values($1,'teacher',true,'Existing Teacher','teacher@example.test')",[teacher]);
  await asUser(null,()=>rpc('server_provision_school_admin',[teacher,'teacher@example.test','Ignored Name']),'service_role');
  const kept=(await query('select role,admin,display_name,email from public.profiles where user_id=$1',[teacher]))[0];
  assert.deepEqual(kept,{role:'teacher',admin:true,display_name:'Existing Teacher',email:'teacher@example.test'});

  await query("insert into auth.users(id,email,email_confirmed_at,raw_app_meta_data) values($1,'student@example.test',now(),'{\"role\":\"student\"}')",[student]);
  await query("insert into public.profiles(user_id,role,active,display_name,email) values($1,'student',true,'Student','student@example.test')",[student]);
  await assert.rejects(asUser(null,()=>rpc('server_provision_school_admin',[student,'student@example.test','Student']),'service_role'),e=>e.code==='22023');
  await assert.rejects(asUser(null,()=>rpc('server_provision_school_admin',[newAdmin,'someoneelse@example.test','Principal']),'service_role'),e=>e.code==='22023');
  await asUser(null,()=>rpc('server_record_admin_invitation',[newAdmin,'principal@example.test',true]),'service_role');
  const events=await query('select target_email,event from public.admin_onboarding_events where target_user=$1 order by id',[newAdmin]);
  assert.deepEqual(events.map(e=>e.event),['provisioned','provisioned','invitation_sent']);
  assert.ok(events.every(e=>e.target_email==='principal@example.test'));
});
after(async () => { await db.close(); });

test('ended, mismatched and expired Auth sessions lose Data API and RLS access',async()=>{
  for(const role of ['anon','service_role']) {
    await asUser(null,()=>query('select private.enforce_active_session()'),role);
  }
  for(const actor of ['admin','teacher']) {
    await asUser(actor,async()=>{
      await query('select private.enforce_active_session()');
      assert.equal((await query('select * from public.profiles where user_id=$1',[ids[actor]])).length,1);
      await db.exec('reset role');
      await query('delete from auth.sessions where id=$1',[ids[actor]]);
      await db.exec('set role authenticated');
      await denied(query('select private.enforce_active_session()'));
      assert.deepEqual(await query('select * from public.profiles'),[]);
    });
  }
  await asUser('teacher',async()=>{
    await db.exec('reset role');
    await query("update auth.sessions set not_after=now()-interval '1 minute' where id=$1",[ids.teacher]);
    await db.exec('set role authenticated');
    await denied(query('select private.enforce_active_session()'));
    await query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:ids.admin,session_id:ids.teacher,role:'authenticated'})]);
    await denied(query('select private.enforce_active_session()'));
  });
  await query('delete from auth.sessions');
});

test('every migration table enables RLS; clients have no private table or helper access', async () => {
  const tables = await query(`select n.nspname, c.relname, c.relrowsecurity from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname in ('public','private') and c.relkind='r'`);
  assert.ok(tables.length >= 9);
  assert.ok(tables.every(t => t.relrowsecurity));
  await asUser('student', async () => {
    await denied(query('select * from private.student_invites'));
    await denied(query("select private.take_rate_limit('bypass', 100)"));
    await denied(query('select private.new_invite($1,$2)', [randomUUID(), ids.student]));
    await denied(query('select * from auth.users'));
  });
  await asUser(null, async () => {
    await denied(query('select * from public.classes'));
    await denied(rpc('join_student', ['S-001', 'ABCDEF']));
  }, 'anon');
  const functions = await query(`select p.proname,p.proconfig from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private') and p.prosecdef`);
  assert.ok(functions.length > 0);
  assert.ok(functions.every(f => f.proconfig?.includes('search_path=""')));
});

test('only live approved admins create classes; teachers see only their classes', async () => {
  await asUser('teacher', () => denied(rpc('create_class', [ids.teacher, 4, 'No', 'AP'])));
  await asUser('unapproved', () => denied(rpc('create_class', [ids.teacher, 4, 'No', 'AP'])), 'authenticated', 'admin');
  const c = await asUser('admin', () => rpc('create_class', [ids.teacher, 4, 'Synthetic Rizal', 'AP']));
  classId = c.classId;
  const other = await asUser('admin', () => rpc('create_class', [ids.otherTeacher, 5, 'Synthetic Other', 'AP']));
  otherClassId = other.classId;
  assert.notEqual(c.classCode, other.classCode);
  await asUser('teacher', async () => {
    assert.deepEqual((await query('select id from public.classes')).map(r => r.id), [classId]);
    await denied(query("update public.classes set status='archived' where id=$1", [classId]));
  });
  await query('update public.profiles set active=false where user_id=$1', [ids.admin]);
  await asUser('admin', async () => {
    await denied(rpc('create_class', [ids.teacher, 4, 'Revoked', 'AP']));
    assert.equal((await query('select * from public.classes')).length, 0);
  });
  await query('update public.profiles set active=true where user_id=$1', [ids.admin]);
});

test('provisioning enforces official numbers, hashes codes and rejects duplicate numbers', async () => {
  await asUser('teacher', () => denied(rpc('provision_student', [classId, 'Synthetic Learner', 'S-001'])));
  const result = await asUser('admin', () => rpc('provision_student', [classId, 'Synthetic Learner', 's-001']));
  assert.equal(result.studentNumber, 'S-001');
  assert.match(result.code, /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/);
  studentId = result.studentId; code = result.code;
  assert.deepEqual(await asUser('admin', () => rpc('provision_student', [otherClassId, 'Duplicate', 'S-001'])),
    {error: 'student_number_exists'});
  const invites = await query('select * from private.student_invites');
  assert.equal(invites.length, 1);
  assert.match(invites[0].code_hash, /^[a-f0-9]{64}$/);
  assert.ok(!JSON.stringify(invites).includes(code));
  assert.deepEqual(await asUser('admin', () => rpc('provision_student', [classId, 'Invalid', 'bad number'])),
    {error: 'invalid_student'});
});

test('join checks number/code, binds official identity, is idempotent and blocks reuse by another device', async () => {
  assert.deepEqual(await asUser('student', () => rpc('join_student', ['S-002', code])), {error:'invalid_code'});
  const joined = await asUser('student', () => rpc('join_student', ['s-001', code]));
  assert.equal(joined.studentId, studentId);
  assert.equal(joined.classId, classId);
  assert.equal((await query('select display_name from public.profiles where user_id=$1', [ids.student]))[0].display_name,
    'Synthetic Learner');
  assert.equal((await asUser('student', () => rpc('join_student', ['S-001', code]))).studentId, studentId);
  assert.deepEqual(await asUser('otherStudent', () => rpc('join_student', ['S-001', code])), {error:'invalid_code'});
  await asUser('student', async () => {
    assert.equal((await query('select * from public.roster')).length, 1);
    assert.deepEqual((await query('select id from public.classes')).map(r=>r.id), [classId]);
    await denied(query("update public.profiles set role='admin' where user_id=$1", [ids.student]));
    await denied(query("insert into public.student_progress(student_id,state) values ($1,'{\"xp\":999}')", [studentId]));
    await denied(query('update public.enrollments set active=true'));
    await denied(rpc('create_class', [ids.teacher,4,'Escalate','AP']));
  });
  await asUser('otherStudent', async () => {
    assert.equal((await query('select * from public.roster')).length, 0);
    assert.equal((await query('select * from public.enrollments')).length, 0);
  });
});

test('live teacher disablement revokes teacher and student access without refreshing JWTs', async () => {
  await query('update public.profiles set active=false where user_id=$1', [ids.teacher]);
  await asUser('teacher', async () => {
    assert.equal((await query('select * from public.classes')).length, 0);
    assert.equal((await query('select * from public.roster')).length, 0);
    await denied(rpc('issue_student_code', [studentId]));
  });
  await asUser('student', async () => {
    assert.equal((await query('select * from public.classes')).length, 0);
    assert.equal((await query('select * from public.roster')).length, 0);
  });
  await asUser('admin', () => assert.rejects(rpc('create_class', [ids.teacher,4,'Disabled','AP']),
    error => error.code === '22023'));
  await query('update public.profiles set active=true where user_id=$1', [ids.teacher]);
});

test('recovery preserves progress, invalidates previous codes and removes old-device access', async () => {
  await query('insert into public.student_progress(student_id,state) values ($1,$2)', [studentId, {xp:42}]);
  const replacement = await asUser('teacher', () => rpc('issue_student_code', [studentId]));
  assert.notEqual(replacement.code, code);
  assert.deepEqual(await asUser('student', () => rpc('join_student', ['S-001', code])), {error:'invalid_code'});
  const joined = await asUser('recovery', () => rpc('join_student', ['S-001', replacement.code]));
  assert.equal(joined.studentId, studentId);
  await asUser('student', async () => {
    assert.equal((await query('select * from public.student_progress')).length,0);
    assert.equal((await query('select * from public.roster')).length,0);
    assert.equal((await query('select * from public.classes')).length,0);
  });
  await asUser('recovery', async () => assert.equal((await query('select state from public.student_progress'))[0].state.xp,42));
  await asUser('teacher', async () => assert.equal((await query('select state from public.student_progress'))[0].state.xp,42));
});

test('failed join throttles persist; anonymous users cannot spoof staff via a JWT role alone', async () => {
  for (let i=0;i<5;i++) {
    assert.deepEqual(await asUser('unapproved', () => rpc('join_student',['INVALID','ABCDEF'])),{error:'invalid_code'});
  }
  assert.deepEqual(await asUser('unapproved', () => rpc('join_student',['INVALID','ABCDEF'])),{error:'rate_limited'});
  const count=(await query('select count from private.rate_limits where key=$1',[`join:${ids.unapproved}`]))[0].count;
  assert.equal(count,6);
  await asUser('unapproved', () => denied(rpc('create_class',[ids.teacher,4,'Spoof','AP'])), 'authenticated','admin');
});

test('expired invites, archived classes and disabled student profiles fail closed', async () => {
  const fresh = await asUser('teacher', () => rpc('issue_student_code',[studentId]));
  await query("update private.student_invites set expires_at=now()-interval '1 second' where not invalidated");
  assert.deepEqual(await asUser('recovery', () => rpc('join_student',['S-001',fresh.code])),{error:'invalid_code'});
  const next = await asUser('teacher', () => rpc('issue_student_code',[studentId]));
  await query("update public.classes set status='archived' where id=$1",[classId]);
  assert.deepEqual(await asUser('recovery', () => rpc('join_student',['S-001',next.code])),{error:'invalid_code'});
  await query("update public.classes set status='active' where id=$1",[classId]);
  await query('update public.profiles set active=false where user_id=$1',[ids.recovery]);
  assert.deepEqual(await asUser('recovery', () => rpc('join_student',['S-001',next.code])),{error:'account_unavailable'});
});

test('official codes preserve verbal format, normalize sections, retry collisions and fail on exhaustion', async () => {
  for (const [section, base] of [['Rizal','RIZAL'], ['Bonifacio','BONI'], ['Niño','NINO'], ['123','CLASS']]) {
    const created = [];
    for (let i = 0; i < 26; i++) {
      const c = await asUser('admin', () => rpc('create_class', [ids.teacher, 4, section, 'AP']));
      assert.equal(c.classCode, `${base}-4${String.fromCharCode(65+i)}`);
      created.push(c.classId);
    }
    await assert.rejects(asUser('admin', () => rpc('create_class', [ids.teacher,4,section,'AP'])),
      error => error.code === '23505');
    await query('delete from public.classes where id = any($1::uuid[])', [created]);
  }
});

test('local config exposes only public and enables anonymous student sign-ins', async () => {
  const config = await readFile(new URL('../config.toml', import.meta.url), 'utf8');
  assert.match(config, /^schemas = \["public"\]$/m);
  assert.match(config, /^enable_anonymous_sign_ins = true$/m);
});

test('class requests require approval and can be decided only once', async () => {
  await asUser('student', () => denied(rpc('request_class',[4,'Request','AP',''])));
  const request=await asUser('teacher',()=>rpc('request_class',[4,'Request','AP','Synthetic request']));
  await asUser('otherTeacher',async()=>assert.equal((await query('select * from public.class_requests')).length,0));
  const approved=await asUser('admin',()=>rpc('approve_class_request',[request.requestId,null,null,null,null]));
  assert.ok(approved.classId);
  await assert.rejects(asUser('admin',()=>rpc('approve_class_request',[request.requestId,null,null,null,null])),e=>e.code==='22023');
  await asUser('teacher',async()=>assert.equal((await query('select status from public.class_requests'))[0].status,'approved'));
});

test('admins can decline a pending class request with a reason, once', async () => {
  const request=await asUser('teacher',()=>rpc('request_class',[5,'Decline','AP','Please add this class']));
  await asUser('teacher',()=>denied(rpc('decline_class_request',[request.requestId,'self'])));
  assert.deepEqual(await asUser('admin',()=>rpc('decline_class_request',[request.requestId,'  Duplicate section  '])),{});
  const [row]=await query('select status,note,decision_note,decided_at,class_id from public.class_requests where id=$1',[request.requestId]);
  assert.equal(row.status,'declined');
  assert.equal(row.note,'Please add this class','the teacher note is kept');
  assert.equal(row.decision_note,'Duplicate section');
  assert.ok(row.decided_at);
  assert.equal(row.class_id,null);
  await assert.rejects(asUser('admin',()=>rpc('decline_class_request',[request.requestId,'again'])),e=>e.code==='22023');
  const blank=await asUser('teacher',()=>rpc('request_class',[5,'Decline B','AP','']));
  await asUser('admin',()=>rpc('decline_class_request',[blank.requestId,'']));
});

test('class reassignment is atomic and invalidates student access and outstanding codes', async () => {
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,4,'Transfer','AP']));
  const issued=await asUser('admin',()=>rpc('provision_student',[c.classId,'Synthetic Transfer','TRANSFER-1']));
  ids.transfer=randomUUID(); await query('insert into auth.users(id) values ($1)',[ids.transfer]);
  await asUser('transfer',()=>rpc('join_student',['TRANSFER-1',issued.code]));
  await query('insert into public.student_progress(student_id,state) values ($1,$2)',[issued.studentId,{xp:17}]);
  await asUser('admin',()=>rpc('update_class',[c.classId,ids.otherTeacher,4,'Transfer','AP']));
  await asUser('transfer',async()=>assert.equal((await query('select * from public.student_progress')).length,0));
  assert.equal((await query('select active from public.enrollments where user_id=$1',[ids.transfer]))[0].active,false);
  assert.equal((await query('select state from public.student_progress where student_id=$1',[issued.studentId]))[0].state.xp,17);
  await asUser('teacher',()=>denied(rpc('issue_student_code',[issued.studentId])));
  await asUser('otherTeacher',async()=>assert.ok((await rpc('issue_student_code',[issued.studentId])).code));
});

test('class metadata edits preserve enrollment and progress; grade changes still revoke access', async () => {
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,4,'Metadata','AP']));
  const issued=await asUser('admin',()=>rpc('provision_student',[c.classId,'Synthetic Metadata','META-1']));
  ids.metadata=randomUUID();await query('insert into auth.users(id) values ($1)',[ids.metadata]);
  await asUser('metadata',()=>rpc('join_student',['META-1',issued.code]));
  await query('insert into public.student_progress(student_id,state) values ($1,$2)',[issued.studentId,{xp:29}]);
  await asUser('teacher',()=>denied(rpc('update_class',[c.classId,ids.otherTeacher,4,'Forged','AP'])));
  await asUser('admin',()=>rpc('update_class',[c.classId,ids.teacher,4,'Renamed','History']));
  assert.equal((await query('select active from public.enrollments where user_id=$1',[ids.metadata]))[0].active,true);
  assert.equal((await query('select state from public.student_progress where student_id=$1',[issued.studentId]))[0].state.xp,29);
  await asUser('metadata',async()=>assert.equal((await query('select section,subject from public.classes where id=$1',[c.classId]))[0].section,'Renamed'));
  await asUser('admin',()=>rpc('update_class',[c.classId,ids.teacher,5,'Renamed','History']));
  assert.equal((await query('select active from public.enrollments where user_id=$1',[ids.metadata]))[0].active,false);
  await asUser('metadata',async()=>assert.equal((await query('select * from public.student_progress')).length,0));
  assert.equal((await query('select state from public.student_progress where student_id=$1',[issued.studentId]))[0].state.xp,29);
});

test('chapter gates default open and only the owning teacher may set an explicit lock', async () => {
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,4,'Gate Test','AP']));
  assert.deepEqual(await query('select * from public.chapter_gates where class_id=$1',[c.classId]),[]);
  await asUser('admin',()=>denied(rpc('set_chapter_gate',[c.classId,'synthetic-venue',true])));
  await asUser('otherTeacher',()=>denied(rpc('set_chapter_gate',[c.classId,'synthetic-venue',true])));
  await asUser('student',()=>denied(rpc('set_chapter_gate',[c.classId,'synthetic-venue',true])));
  await asUser('teacher',()=>rpc('set_chapter_gate',[c.classId,'synthetic-venue',true]));
  assert.equal((await query('select locked from public.chapter_gates where class_id=$1',[c.classId]))[0].locked,true);
  await asUser('otherTeacher',async()=>assert.deepEqual(await query('select * from public.chapter_gates where class_id=$1',[c.classId]),[]));
});

test('moving a roster entry preserves its identity and progress, revokes enrollment, and updates counts', async () => {
  const first=await asUser('admin',()=>rpc('create_class',[ids.teacher,4,'MoveFrom','AP']));
  const second=await asUser('admin',()=>rpc('create_class',[ids.otherTeacher,5,'MoveTo','AP']));
  const issued=await asUser('admin',()=>rpc('provision_student',[first.classId,'Synthetic Move','MOVE-1']));
  ids.move=randomUUID(); await query('insert into auth.users(id) values ($1)',[ids.move]);
  await asUser('move',()=>rpc('join_student',['MOVE-1',issued.code]));
  await query('insert into public.student_progress(student_id,state) values ($1,$2)',[issued.studentId,{xp:23}]);
  const result=await asUser('admin',()=>rpc('update_student_roster',[issued.studentId,second.classId,'Synthetic Renamed','MOVE-2']));
  assert.deepEqual(result,{});
  const e=(await query('select * from public.enrollments where user_id=$1',[ids.move]))[0];
  assert.equal(e.active,false); assert.equal(e.class_id,second.classId);
  assert.equal((await query('select student_count from public.classes where id=$1',[first.classId]))[0].student_count,0);
  assert.equal((await query('select student_count from public.classes where id=$1',[second.classId]))[0].student_count,1);
  assert.equal((await query('select state from public.student_progress where student_id=$1',[issued.studentId]))[0].state.xp,23);
  await asUser('admin',()=>rpc('deactivate_student',[issued.studentId]));
  assert.equal((await query('select student_count from public.classes where id=$1',[second.classId]))[0].student_count,0);
});

test('school settings are admin-only and disabled teachers cannot regenerate official codes', async () => {
  await asUser('teacher',()=>denied(rpc('save_school_settings',['Forged','',''])));
  await asUser('admin',()=>rpc('save_school_settings',['Synthetic School','2026-2027','school@example.test']));
  await asUser('teacher',async()=>assert.equal((await query('select school_name from public.school_settings'))[0].school_name,'Synthetic School'));
  await query('update public.profiles set active=false where user_id=$1',[ids.teacher]);
  await asUser('teacher',()=>denied(rpc('regenerate_class_code',[classId])));
  await query('update public.profiles set active=true where user_id=$1',[ids.teacher]);
});

test('progress commits are server-only, revision checked and idempotent across retries', async () => {
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,6,'Progress','AP']));
  const issued=await asUser('admin',()=>rpc('provision_student',[c.classId,'Synthetic Game','GAME-1']));
  ids.game=randomUUID();await query('insert into auth.users(id) values ($1)',[ids.game]);
  await asUser('game',()=>rpc('join_student',['GAME-1',issued.code]));
  await asUser('game',()=>denied(rpc('server_game_context',[ids.game,null])));
  await asUser('admin',()=>denied(rpc('server_game_context',[ids.game,null])));
  const catalog={trackId:'synthetic-track',gradeLevel:6},state={trackId:'synthetic-track',xp:1};
  const context=await asUser(null,()=>rpc('server_game_context',[ids.game,null]),'service_role');
  assert.equal(context.revision,0);
  const emptyReceipt=await asUser(null,()=>rpc('server_game_context',[ids.game,'action-1']),'service_role');
  assert.equal(emptyReceipt.receipt,null);
  const args=[ids.game,0,state,catalog,'action-1','hash-1',{correct:true}];
  const saved=await asUser(null,()=>rpc('server_commit_game',args),'service_role');
  assert.equal(saved.state.xp,1);
  const receipt=await asUser(null,()=>rpc('server_game_context',[ids.game,'action-1']),'service_role');
  assert.equal(receipt.receipt.requestHash,'hash-1');
  const repeated=await asUser(null,()=>rpc('server_commit_game',args),'service_role');
  assert.deepEqual(saved,repeated);
  const conflict=await asUser(null,()=>rpc('server_commit_game',[ids.game,0,{...state,xp:2},catalog,'action-2','hash-2',{}]),'service_role');
  assert.equal(conflict.error,'revision_conflict');
  const reused=await asUser(null,()=>rpc('server_commit_game',[ids.game,0,state,catalog,'action-1','different-hash',{}]),'service_role');
  assert.equal(reused.error,'action_id_reused');
  await asUser('game',()=>denied(query('select * from private.quest_catalogs')));
  await asUser('game',async()=>assert.equal((await query('select state from public.student_progress'))[0].state.xp,1));
  await query('update public.profiles set active=false where user_id=$1',[ids.teacher]);
  await asUser(null,()=>denied(rpc('server_commit_game',[ids.game,1,{...state,xp:9},catalog,'action-3','hash-3',{}])),'service_role');
  await query('update public.profiles set active=true where user_id=$1',[ids.teacher]);
});

test('F-09: a null catalog keeps the stored one and is still validated', async () => {
  const stored=async()=> (await query('select q.catalog from private.quest_catalogs q join public.enrollments e on e.student_id=q.student_id where e.user_id=$1',[ids.game]))[0].catalog;
  const before=await stored();
  const revision=(await asUser(null,()=>rpc('server_game_context',[ids.game,null]),'service_role')).revision;
  const saved=await asUser(null,()=>rpc('server_commit_game',[ids.game,revision,{trackId:before.trackId,xp:5},null,'unchanged-1','hash-u1',{}]),'service_role');
  assert.equal(saved.state.xp,5,'state saved');
  assert.deepEqual(await stored(),before,'stored catalog untouched');
  assert.equal((await asUser(null,()=>rpc('server_game_context',[ids.game,null]),'service_role')).revision,revision+1,'revision advanced');
  // The kept catalog is still checked: a state for another track is refused.
  await assert.rejects(asUser(null,()=>rpc('server_commit_game',[ids.game,revision+1,{trackId:'other-track',xp:6},null,'unchanged-2','hash-u2',{}]),'service_role'),
    e=>e.code==='22023');
  // With no stored catalog at all, a null catalog is never accepted.
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,6,'Fresh','AP']));
  const issued=await asUser('admin',()=>rpc('provision_student',[c.classId,'Synthetic Fresh','FRESH-1']));
  ids.fresh=randomUUID();await query('insert into auth.users(id) values ($1)',[ids.fresh]);
  await asUser('fresh',()=>rpc('join_student',['FRESH-1',issued.code]));
  await assert.rejects(asUser(null,()=>rpc('server_commit_game',[ids.fresh,0,{trackId:'synthetic-track',xp:1},null,null,null,{}]),'service_role'),
    e=>e.code==='22023');
});

let classroomClass, classroomStudent, classroomWork;
test('file lesson drafts are server-only, scoped to their owner, and cannot publish before verification',async()=>{
  const args=[ids.teacher,classId,'Private file','text/plain',null,false];
  await asUser('teacher',()=>denied(rpc('server_file_lesson',args)));
  const file=await asUser(null,()=>rpc('server_file_lesson',args),'service_role');
  assert.equal(file.storagePath,`${classId}/${file.lessonId}/source`);
  await assert.rejects(asUser('teacher',()=>rpc('set_lesson_status',[file.lessonId,'published'])),e=>e.code==='22023');
  await asUser(null,()=>denied(rpc('server_file_lesson',[ids.otherTeacher,classId,'Private file','text/plain',file.lessonId,true])),'service_role');
  await asUser(null,()=>rpc('server_file_lesson',[...args.slice(0,4),file.lessonId,true]),'service_role');
  assert.equal((await query('select status from public.lessons where id=$1',[file.lessonId]))[0].status,'published');
});

test('lesson-api failure cleanup removes only its own unverified draft',async()=>{
  // Mirrors supabase/functions/lesson-api discardDraft(). Hosted Supabase gives service_role
  // table privileges by default; this embedded harness grants the same DELETE explicitly.
  await query('grant select, delete on public.lessons to service_role');
  const discard=lessonId=>asUser(null,()=>query(
    "delete from public.lessons where id=$1 and status='draft' and file_verified_at is null returning id",[lessonId]),'service_role');
  const args=[ids.teacher,classId,'Failed upload','text/plain',null,false];
  const failed=await asUser(null,()=>rpc('server_file_lesson',args),'service_role');
  const kept=await asUser(null,()=>rpc('server_file_lesson',[...args.slice(0,2),'Kept draft','text/plain',null,false]),'service_role');
  const published=await asUser(null,()=>rpc('server_file_lesson',[...args.slice(0,2),'Published','text/plain',null,false]),'service_role');
  await asUser(null,()=>rpc('server_file_lesson',[...args.slice(0,2),'Published','text/plain',published.lessonId,true]),'service_role');
  assert.equal((await discard(failed.lessonId)).length,1,'the failed draft is removed');
  assert.equal((await discard(published.lessonId)).length,0,'a published lesson is never removed');
  const remaining=(await query('select id from public.lessons where id = any($1::uuid[])',
    [[failed.lessonId,kept.lessonId,published.lessonId]])).map(r=>r.id);
  assert.deepEqual(remaining.sort(),[kept.lessonId,published.lessonId].sort(),'unrelated lessons stay intact');
  // A retry after cleanup creates a fresh draft and can publish normally.
  const retry=await asUser(null,()=>rpc('server_file_lesson',args),'service_role');
  await asUser(null,()=>rpc('server_file_lesson',[...args.slice(0,4),retry.lessonId,true]),'service_role');
  assert.equal((await query('select status from public.lessons where id=$1',[retry.lessonId]))[0].status,'published');
});
const classroomQuestions=[
  {id:'mc',text:'Choose B',type:'multipleChoice',choices:['A','B'],correctIndex:1,points:5},
  {id:'short',text:'Name our country',type:'shortAnswer',choices:[],answer:'Pilipinas',points:5},
];
test('teacher lessons and work reach only the enrolled student, without private keys or hidden scores',async()=>{
  const c=await asUser('admin',()=>rpc('create_class',[ids.teacher,4,'Classroom','AP']));classroomClass=c.classId;
  const issued=await asUser('admin',()=>rpc('provision_student',[c.classId,'Synthetic Classroom','CLASSROOM-1']));classroomStudent=issued.studentId;
  ids.classroom=randomUUID();await query('insert into auth.users(id) values ($1)',[ids.classroom]);
  await asUser('classroom',()=>rpc('join_student',['CLASSROOM-1',issued.code]));
  await asUser('otherTeacher',()=>denied(rpc('publish_text_lesson',[c.classId,'Forged','No',null,'published'])));
  const lesson=await asUser('teacher',()=>rpc('publish_text_lesson',[c.classId,'Our country','Read about the Philippines.',null,'published']));
  await asUser('teacher',()=>rpc('publish_text_lesson',[c.classId,'Secret draft','Not published',null,'draft']));
  const work=await asUser('teacher',()=>rpc('save_classwork',[c.classId,'Classroom quiz','quiz','published',
    {attempts:2,timeLimitMinutes:10,showScoreImmediately:false},classroomQuestions,null,new Date(Date.now()+86400000).toISOString()]));
  classroomWork=work.workId;
  const overview=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  assert.equal(overview.studentName,'Synthetic Classroom');assert.equal(overview.items.length,1);
  assert.equal(overview.materials.length,1);assert.equal(overview.materials[0].title,'Our country');
  assert.ok(!JSON.stringify(overview).includes('correctIndex'));
  await asUser('classroom',()=>denied(query('select * from private.classwork_questions')));
  await asUser('classroom',()=>denied(rpc('teacher_workspace',[])));
  const begun=await asUser('classroom',()=>rpc('begin_student_activity',[classroomWork,false]));
  assert.equal(begun.questions.length,2);assert.ok(!JSON.stringify(begun.questions).includes('correctIndex'));
  const resumed=await asUser('classroom',()=>rpc('begin_student_activity',[classroomWork,false]));
  assert.equal(resumed.startedAt,begun.startedAt);assert.deepEqual(resumed.questions,begun.questions);
  const submitted=await asUser('classroom',()=>rpc('submit_student_activity',[classroomWork,[1,'wrong'],'']));
  assert.equal(submitted.score,null);assert.equal(submitted.status,'Turned in');
  const workspace=await asUser('teacher',()=>rpc('teacher_workspace',[]));
  assert.equal(workspace.submissions.find(s=>s.work_id===classroomWork).score,5);
  await asUser('classroom',()=>rpc('record_lesson_read',[lesson.lessonId]));
  await asUser('classroom',()=>rpc('record_lesson_read',[lesson.lessonId]));
  assert.equal((await query('select count(*)::int as n from public.lesson_reads where student_id=$1',[classroomStudent]))[0].n,1);
});

test('classroom metadata edit reaches its student without changing submissions or exposing another class',async()=>{
  const before=(await query('select id,score,max_score from public.submissions where work_id=$1',[classroomWork]))[0];
  await asUser('admin',()=>rpc('update_class',[classroomClass,ids.teacher,4,'Updated Classroom','History']));
  const own=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  assert.equal(own.className,'Grade 4 - Updated Classroom');
  assert.equal(own.subject,'History');
  assert.equal(own.items.length,1);
  assert.equal((await query('select active from public.enrollments where user_id=$1',[ids.classroom]))[0].active,true);
  assert.deepEqual((await query('select id,score,max_score from public.submissions where work_id=$1',[classroomWork]))[0],before);
  await asUser('game',async()=>assert.deepEqual(await query('select * from public.classes where id=$1',[classroomClass]),[]));
});

test('teacher return, best-score retakes, idempotent submission and scoped reopening remain server authoritative',async()=>{
  const submission=(await query('select id from public.submissions where work_id=$1',[classroomWork]))[0];
  await asUser('otherTeacher',()=>denied(rpc('return_submission',[submission.id,8,'Forged'])));
  await asUser('teacher',()=>rpc('return_submission',[submission.id,8,'Keep practicing.']));
  const before=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  assert.equal(before.items[0].score,8);assert.equal(before.items[0].feedback,'Keep practicing.');
  await asUser('classroom',()=>rpc('begin_student_activity',[classroomWork,true]));
  const retake=await asUser('classroom',()=>rpc('submit_student_activity',[classroomWork,[0,'wrong'],'']));
  assert.equal(retake.attemptsUsed,2);assert.equal(retake.canRetake,false);assert.equal(retake.score,null);
  assert.equal((await query('select score from public.submissions where id=$1',[submission.id]))[0].score,8);
  const duplicate=await asUser('classroom',()=>rpc('submit_student_activity',[classroomWork,[0,'wrong'],'']));
  assert.equal(duplicate.attemptsUsed,2);
  await asUser('otherTeacher',()=>denied(rpc('reopen_student_attempt',[classroomWork,classroomStudent])));
  await asUser('teacher',()=>rpc('reopen_student_attempt',[classroomWork,classroomStudent]));
  const reopened=await asUser('classroom',()=>rpc('begin_student_activity',[classroomWork,true]));
  assert.equal(reopened.attemptNumber,3);
  await query("update private.student_attempts set started_at=now()-interval '11 minutes' where work_id=$1",[classroomWork]);
  await assert.rejects(asUser('classroom',()=>rpc('submit_student_activity',[classroomWork,[1,'Pilipinas'],''])),e=>e.code==='22023'&&/time limit/.test(e.message));
});

test('per-attempt shuffling maps answers back to the private key, and question edits invalidate an active attempt',async()=>{
  const work=await asUser('teacher',()=>rpc('save_classwork',[classroomClass,'Shuffled quiz','quiz','published',
    {shuffleQuestions:true,shuffleChoices:true,showScoreImmediately:true},classroomQuestions,null,null]));
  const begun=await asUser('classroom',()=>rpc('begin_student_activity',[work.workId,false]));
  const answers=begun.questions.map(q=>q.type==='shortAnswer'?'  PILIPINAS  ':q.choices.indexOf('B'));
  const result=await asUser('classroom',()=>rpc('submit_student_activity',[work.workId,answers,'']));
  assert.equal(result.score,10);assert.equal(result.maxScore,10);assert.equal(result.status,'Returned');
  const edit=await asUser('teacher',()=>rpc('save_classwork',[classroomClass,'Edited quiz','quiz','published',{},classroomQuestions,null,null]));
  await asUser('classroom',()=>rpc('begin_student_activity',[edit.workId,false]));
  await asUser('teacher',()=>rpc('save_classwork',[classroomClass,'Edited quiz','quiz','published',{},
    [{...classroomQuestions[0],text:'Changed question'},classroomQuestions[1]],edit.workId,null]));
  await assert.rejects(asUser('classroom',()=>rpc('submit_student_activity',[edit.workId,[1,'Pilipinas'],''])),e=>e.code==='22023'&&/updated/.test(e.message));
  await asUser('teacher',()=>rpc('reopen_student_attempt',[edit.workId,classroomStudent]));
  assert.equal((await asUser('classroom',()=>rpc('begin_student_activity',[edit.workId,false]))).questions[0].text,'Changed question');
});

test('attendance is owner-only, roster-checked, never in the future, and upserts one mark per day',async()=>{
  const today=(await query("select private.school_today()::text as d"))[0].d;
  const tomorrow=(await query("select (private.school_today()+1)::text as d"))[0].d;
  const mark=[{studentId:classroomStudent,status:'late',remark:'Bus delay'}];
  await asUser('otherTeacher',()=>denied(rpc('attendance_sheet',[classroomClass,today])));
  await asUser('otherTeacher',()=>denied(rpc('save_attendance',[classroomClass,today,mark])));
  await asUser('classroom',()=>denied(rpc('save_attendance',[classroomClass,today,mark])));
  await assert.rejects(asUser('teacher',()=>rpc('save_attendance',[classroomClass,tomorrow,mark])),e=>e.code==='22023');
  await assert.rejects(asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,[{studentId:classroomStudent,status:'asleep'}]])),e=>e.code==='22023');
  await assert.rejects(asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,[{studentId:studentId,status:'present'}]])),e=>e.code==='22023');
  await assert.rejects(asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,[]])),e=>e.code==='22023');
  assert.equal((await asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,mark]))).saved,1);
  await asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,[{studentId:classroomStudent,status:'present',remark:''}]]));
  const sheet=await asUser('teacher',()=>rpc('attendance_sheet',[classroomClass,today]));
  const row=sheet.students.find(s=>s.id===classroomStudent);
  assert.equal(row.status,'present');assert.equal(row.remark,'');assert.equal(row.week.length,7,'Monday–Sunday: quests (and attendance) happen every day');
  assert.equal(row.activeThatDay,true,'lesson reads and submissions today count as app activity');
  assert.ok(sheet.savedAt);
  assert.equal((await query('select count(*)::int as n from public.attendance where student_id=$1',[classroomStudent]))[0].n,1);
  await asUser('teacher',()=>denied(query("insert into public.attendance(class_id,student_id,day,status,recorded_by) values($1,$2,current_date,'present',$3)",[classroomClass,classroomStudent,ids.teacher])));
  await asUser('teacher',async()=>assert.equal((await query('select * from public.attendance')).length,1));
  await asUser('otherTeacher',async()=>assert.equal((await query('select * from public.attendance')).length,0));
  await asUser('classroom',async()=>assert.equal((await query('select * from public.attendance')).length,0));
});

test('reminders reach only the chosen student as pinned posts and refresh their classroom',async()=>{
  const revision=async()=>(await query('select revision from public.classroom_events where class_id=$1',[classroomClass]))[0]?.revision??0;
  await asUser('otherTeacher',()=>denied(rpc('send_reminder',[classroomClass,[classroomStudent],'Forged',null])));
  await asUser('classroom',()=>denied(rpc('send_reminder',[classroomClass,[classroomStudent],'Self',null])));
  await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent],'   ',null])),e=>e.code==='22023');
  await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[],'Hello',null])),e=>e.code==='22023');
  await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[studentId],'Wrong class',null])),e=>e.code==='22023');
  const foreignWork=(await query('select id from public.classwork where class_id<>$1 limit 1',[classroomClass]))[0]?.id;
  if(foreignWork)await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent],'Wrong work',foreignWork])),e=>e.code==='22023');
  const before=await revision();
  const sent=await asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent,classroomStudent],'Please finish your quiz today.',classroomWork]));
  assert.equal(sent.sent,1,'duplicate student ids send once');
  assert.ok(Number(await revision())>Number(before),'open student apps are told to refresh');
  const classroom=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  const first=classroom.announcements[0];
  assert.equal(first.pinned,true);assert.equal(first.title,'Reminder: Classroom quiz');
  assert.equal(first.body,'Please finish your quiz today.');
  assert.ok(classroom.items.length>0&&classroom.materials.length>0,'the rest of the classroom is unchanged');
  await asUser('classroom',async()=>assert.equal((await query('select * from public.reminders')).length,0));
  await asUser('otherTeacher',async()=>assert.equal((await query('select * from public.reminders')).length,0));
  await asUser('teacher',async()=>assert.equal((await query('select * from public.reminders')).length,1));
  await asUser('teacher',()=>denied(query("insert into public.reminders(class_id,student_id,message,sent_by) values($1,$2,'x',$3)",[classroomClass,classroomStudent,ids.teacher])));
  await query("update public.reminders set created_at=now()-interval '15 days'");
  const later=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  assert.ok(!later.announcements.some(a=>a.reminder),'reminders older than 14 days drop off');
});

test('attendance and reminders stay private to their class, student, active teacher and live session',async()=>{
  const today=(await query("select private.school_today()::text as d"))[0].d;
  // A classmate in the same class never sees another student's reminder.
  const mate=await asUser('admin',()=>rpc('provision_student',[classroomClass,'Synthetic Classmate','CLASSROOM-2']));
  ids.classmate=randomUUID();await query('insert into auth.users(id) values ($1)',[ids.classmate]);
  await asUser('classmate',()=>rpc('join_student',['CLASSROOM-2',mate.code]));
  await asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent],'Only for the first student.',null]));
  const own=await asUser('classroom',()=>rpc('get_student_classroom',[]));
  assert.ok(own.announcements.some(a=>a.body==='Only for the first student.'));
  const other=await asUser('classmate',()=>rpc('get_student_classroom',[]));
  assert.ok(!other.announcements.some(a=>a.reminder),'a classmate sees no reminder meant for someone else');
  // Students cannot open the attendance sheet; signed-out callers cannot call any of the three.
  await asUser('classroom',()=>denied(rpc('attendance_sheet',[classroomClass,today])));
  await asUser(null,()=>denied(rpc('attendance_sheet',[classroomClass,today])),'anon');
  await asUser(null,()=>denied(rpc('save_attendance',[classroomClass,today,[{studentId:classroomStudent,status:'present'}]])),'anon');
  await asUser(null,()=>denied(rpc('send_reminder',[classroomClass,[classroomStudent],'x',null])),'anon');
  // A deactivated teacher loses access to their own class.
  await query('update public.profiles set active=false where user_id=$1',[ids.teacher]);
  try{
    await asUser('teacher',()=>denied(rpc('attendance_sheet',[classroomClass,today])));
    await asUser('teacher',()=>denied(rpc('send_reminder',[classroomClass,[classroomStudent],'Still here?',null])));
  }finally{await query('update public.profiles set active=true where user_id=$1',[ids.teacher]);}
  // A reminder may only cite published work the chosen students can see, or its title would leak.
  const draft=await asUser('teacher',()=>rpc('save_classwork',[classroomClass,'Unreleased draft','quiz','draft',{},classroomQuestions,null,null]));
  await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent],'Coming soon',draft.workId])),e=>e.code==='22023');
  const onlyFirst=await asUser('teacher',()=>rpc('save_classwork',[classroomClass,'Just for one student','quiz','published',
    {assignedStudentIds:[classroomStudent]},classroomQuestions,null,null]));
  await assert.rejects(asUser('teacher',()=>rpc('send_reminder',[classroomClass,[mate.studentId],'Do this',onlyFirst.workId])),e=>e.code==='22023');
  assert.equal((await asUser('teacher',()=>rpc('send_reminder',[classroomClass,[classroomStudent],'Do this',onlyFirst.workId]))).sent,1);
  // A revoked teacher session reads nothing from either table, even with direct queries.
  await asUser('teacher',()=>rpc('save_attendance',[classroomClass,today,[{studentId:classroomStudent,status:'present'}]]));
  await query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:ids.teacher,session_id:randomUUID(),role:'authenticated',app_metadata:{role:'teacher'}})]);
  await db.exec('set role authenticated');
  try{
    assert.equal((await query('select * from public.attendance')).length,0,'revoked session reads no attendance');
    assert.equal((await query('select * from public.reminders')).length,0,'revoked session reads no reminders');
  }finally{await db.exec('reset role');}
});
