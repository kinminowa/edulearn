#!/usr/bin/env node
// Restores a backup made by tools/ops/backup.mjs into an EMPTY, isolated Postgres database and checks
// it against the backup's manifest: every table's row count, row-level security, policies and
// lesson-file hashes. Exits 1 on any mismatch. Never point it at a Supabase project.
// Usage: node tools/ops/restore-check.mjs <backup-folder> <postgresql://...empty target...>
import {readFile, writeFile} from 'node:fs/promises';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {join} from 'node:path';

const [folder, target] = process.argv.slice(2);
if (!folder || !target) throw Error('Usage: node tools/ops/restore-check.mjs <backup-folder> <postgresql://empty-target>');
if (/supabase\.(co|com|in)/.test(target)) throw Error('Refusing to restore into a Supabase project; use an isolated database.');
const bin = name => process.env.PG_BIN ? join(process.env.PG_BIN, name) : name;
const redact = text => String(text).replace(/postgres(ql)?:\/\/[^\s]+/g, 'postgresql://***');
function run(name, args, {allowFail = false} = {}) {
  const r = spawnSync(bin(name), args, {encoding: 'utf8', maxBuffer: 1 << 28, windowsHide: true, env: {...process.env, PGOPTIONS: '-c timezone=UTC'}});
  if (r.status !== 0 && !allowFail) throw Error(`${name} failed: ${redact(r.stderr || r.stdout).slice(0, 500)}`);
  return r;
}
const query = sql => run('psql', ['--dbname', target, '--no-psqlrc', '--tuples-only', '--no-align', '--set', 'ON_ERROR_STOP=1', '--command', sql]).stdout.trim();
const manifest = JSON.parse(await readFile(join(folder, 'manifest.json'), 'utf8'));
if (Number(query(`select count(*) from pg_namespace where nspname in ('private','auth')`)) > 0) throw Error('Target database is not empty.');

// 1. The pieces Supabase normally provides: API roles, auth helpers, and the user list that
//    application tables reference. Passwords and sessions are not part of this check.
const users = JSON.parse(await readFile(join(folder, 'auth-users.json'), 'utf8'));
const lit = v => `'${String(v).replaceAll("'", "''")}'`;
let prerequisites = `do $$ declare r text; begin
  foreach r in array array['anon','authenticated','authenticator','supabase_admin','postgres'] loop
    if not exists (select 1 from pg_roles where rolname = r) then execute format('create role %I nologin', r); end if; end loop;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin bypassrls; end if; end $$;
create schema auth; create schema if not exists extensions; create extension if not exists pgcrypto with schema extensions;
create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz);
create table auth.sessions(id uuid primary key, user_id uuid references auth.users(id) on delete cascade, not_after timestamptz);
create function auth.jwt() returns jsonb language sql stable as $f$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$f$;
create function auth.uid() returns uuid language sql stable as $f$select (auth.jwt()->>'sub')::uuid$f$;
create function auth.role() returns text language sql stable as $f$select auth.jwt()->>'role'$f$;
grant usage on schema auth, extensions to anon, authenticated, service_role;
grant execute on all functions in schema auth to anon, authenticated, service_role;
`;
for (const u of users) prerequisites += `insert into auth.users values (${lit(u.id)}, ${lit(JSON.stringify(u.app_metadata ?? {}))}, ${u.email ? lit(u.email) : 'null'}, now());\n`;
const prereqFile = join(folder, '.restore-prerequisites.sql');
await writeFile(prereqFile, prerequisites);
run('psql', ['--dbname', target, '--set', 'ON_ERROR_STOP=1', '--quiet', '--file', prereqFile]);

// 2. Restore. The only expected complaint is that the default `public` schema already exists.
const restore = run('pg_restore', ['--dbname', target, '--no-owner', join(folder, 'database.dump')], {allowFail: true});
const errors = (restore.stderr.match(/error: [^\n]*/g) ?? []).filter(e => !/schema "public" already exists/.test(e));

// 3. Compare with the manifest.
const restored = JSON.parse(query(`select coalesce(json_object_agg(t, n),'{}') from (select n.nspname||'.'||c.relname as t,
  (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text::int as n
  from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and n.nspname in ('public','private')) x`));
const tableMismatches = Object.entries(manifest.database.tables).filter(([t, n]) => restored[t] !== n).map(([t, n]) => `${t}: expected ${n}, got ${restored[t]}`);
const rlsTables = Number(query(`select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and n.nspname in ('public','private') and c.relrowsecurity`));
const policies = Number(query(`select count(*) from pg_policies where schemaname in ('public','private')`));
let filesOk = 0; const fileMismatches = [];
for (const f of manifest.storage.files) {
  const bytes = await readFile(join(folder, 'storage', ...f.path.split('/'))).catch(() => null);
  if (bytes && createHash('sha256').update(bytes).digest('hex') === f.sha256) filesOk++; else fileMismatches.push(f.path);
}
const result = {project: manifest.project, backupTaken: manifest.finished,
  restoreErrors: errors.length, firstErrors: errors.slice(0, 3).map(redact),
  tables: {expected: Object.keys(manifest.database.tables).length, mismatches: tableMismatches.slice(0, 5)},
  rows: {expected: manifest.database.rows, restored: Object.values(restored).reduce((a, b) => a + b, 0)},
  rowLevelSecurity: {expected: manifest.database.rlsTables, restored: rlsTables},
  policies: {expected: manifest.database.policies, restored: policies},
  files: {expected: manifest.storage.objects, hashMatched: filesOk, mismatches: fileMismatches.slice(0, 5)},
  authUsersRecreated: users.length};
result.pass = errors.length === 0 && tableMismatches.length === 0 && rlsTables === manifest.database.rlsTables
  && policies === manifest.database.policies && filesOk === manifest.storage.objects;
console.log(JSON.stringify(result, null, 2));
process.exitCode = result.pass ? 0 : 1;
