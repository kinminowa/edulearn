// Chapter 4 (Sections 4.4.1 to 4.4.3) test harness.
// Loads every EduLearn migration into a real PostgreSQL (PGlite) with small
// stand-ins for Supabase Auth, the same way the existing backend tests do.
// Only synthetic accounts are created. No hosted project is contacted.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

export async function createDatabase(names = []) {
  const db = new PGlite({ extensions: { pgcrypto } });
  const ids = {};
  const roles = {};
  const query = async (sql, values = []) => (await db.query(sql, values)).rows;
  const rpc = async (name, args = []) => {
    const placeholders = args.map((_, i) => `$${i + 1}`).join(',');
    return (await query(`select public.${name}(${placeholders}) as value`, args))[0].value;
  };

  // Run `body` as a signed-in user (by name), or as anon/service_role when name is null.
  async function as(name, body, role = 'authenticated') {
    const claims = name
      ? { sub: ids[name], session_id: ids[name], role, app_metadata: { role: roles[name] } }
      : { role };
    if (name) await query('insert into auth.sessions(id,user_id) values($1,$1) on conflict do nothing', [ids[name]]);
    await query("select set_config('request.jwt.claims',$1,false)", [JSON.stringify(claims)]);
    await db.exec(`set role ${role}`);
    try { return await body(); } finally { await db.exec('reset role'); }
  }
  const anon = body => as(null, body, 'anon');
  const server = body => as(null, body, 'service_role');

  async function addUser(name, role) {
    ids[name] = randomUUID();
    roles[name] = role;
    await query('insert into auth.users(id,raw_app_meta_data,email) values ($1,$2,$3)',
      [ids[name], { role }, `${name.toLowerCase()}@example.test`]);
    if (role !== 'student') {
      await query('insert into public.profiles(user_id,role,active,display_name,email) values ($1,$2,true,$3,$4)',
        [ids[name], role, `Synthetic ${name}`, `${name.toLowerCase()}@example.test`]);
    }
    return ids[name];
  }

  await db.exec(`
    create role anon; create role authenticated; create role service_role bypassrls; create role authenticator;
    create schema auth;
    create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as
      $$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
    create function auth.role() returns text language sql stable as $$select auth.jwt()->>'role'$$;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;`);
  const dir = new URL('../../migrations/', import.meta.url);
  for (const f of (await readdir(dir)).filter(f => f.endsWith('.sql')).sort()) {
    await db.exec(await readFile(new URL(f, dir), 'utf8'));
  }
  for (const [name, role] of names) await addUser(name, role);

  // Admin creates a class for a teacher; returns {classId, classCode}.
  const createClass = (teacher, grade, section, subject = 'Araling Panlipunan') =>
    as('Admin', () => rpc('create_class', [ids[teacher], grade, section, subject]));

  // Admin adds a student to the roster and the student joins with the issued passcode.
  async function enrollStudent(name, classId, studentNumber) {
    if (!ids[name]) await addUser(name, 'student');
    const issued = await as('Admin', () => rpc('provision_student', [classId, `Synthetic ${name}`, studentNumber]));
    if (issued.error) throw new Error(`test setup: provision_student ${studentNumber} returned ${issued.error}`);
    const joined = await as(name, () => rpc('join_student', [studentNumber, issued.code]));
    if (joined.error) throw new Error(`test setup: join_student ${studentNumber} returned ${joined.error}`);
    return { ...issued, joined };
  }

  // Teacher publishes a quiz with the given questions.
  const publishQuiz = (teacher, classId, title, questions, config = {}, due = null) =>
    as(teacher, () => rpc('save_classwork', [classId, title, 'quiz', 'published', config, questions, null, due]));

  return { db, ids, query, rpc, as, anon, server, addUser, createClass, enrollStudent, publishQuiz,
    close: () => db.close() };
}

// Rejected with the given Postgres error code (42501 = access denied, 22023 = invalid input,
// 23514 = check constraint, 23505 = duplicate).
export const rejectsWith = (promise, code) => assert.rejects(promise, e => {
  assert.equal(e.code, code, `expected error ${code}, got ${e.code}: ${e.message}`);
  return true;
});

// Loads the real student-api Edge Function (supabase/functions/student-api/index.ts) and connects
// it to the test database. The bearer token is the test user's name; the function's own code,
// the game engine and every database function run unchanged.
export async function studentApi(h) {
  const { readFile } = await import('node:fs/promises');
  const vm = await import('node:vm');
  const { webcrypto } = await import('node:crypto');
  const { transform } = await import('esbuild');
  const engine = await import('../../functions/_shared/engine.mjs');
  let handler;
  const source = (await readFile(new URL('../../functions/student-api/index.ts', import.meta.url), 'utf8'))
    .replace(/^import .*;\r?\n/gm, '');
  const { code } = await transform(source, { loader: 'ts', target: 'es2022' });
  const client = {
    auth: { getUser: async token => h.ids[token]
      ? { data: { user: { id: h.ids[token] } }, error: null }
      : { data: { user: null }, error: { message: 'invalid token' } } },
    rpc: async (name, args) => {
      const keys = Object.keys(args);
      const sql = `select public.${name}(${keys.map((k, i) => `${k}=>$${i + 1}`).join(',')}) as value`;
      try {
        const rows = await h.server(() => h.query(sql, keys.map(k => args[k])));
        return { data: rows[0].value, error: null };
      } catch (e) { return { data: null, error: { code: e.code, message: e.message } }; }
    },
  };
  vm.runInNewContext(code, { ...engine, Response, TextEncoder, Uint8Array, crypto: webcrypto, console: { error() {} },
    Deno: { env: { get: () => 'local-test' }, serve: fn => { handler = fn; } }, createClient: () => client });
  return async (user, body, method = 'POST') => {
    const headers = { 'content-type': 'application/json' };
    if (user) headers.authorization = `Bearer ${user}`;
    const res = await handler(new Request('https://local.test/student-api',
      { method, headers, body: method === 'POST' ? JSON.stringify(body) : undefined }));
    return { status: res.status, body: res.status === 204 ? null : await res.json() };
  };
}

export const tf = (text, correctIndex = 0, points = 1) =>
  ({ text, type: 'trueFalse', choices: ['Tama', 'Mali'], correctIndex, points });
export const mc = (text, choices, correctIndex, points = 1) =>
  ({ text, type: 'multipleChoice', choices, correctIndex, points });
