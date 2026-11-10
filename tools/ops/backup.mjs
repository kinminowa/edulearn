#!/usr/bin/env node
// Verified backup of the connected classroom: database (public, private, auth user data) and lesson
// files, plus a manifest of row counts, security settings and file hashes for the restore check.
//
// Environment (never commit these; in CI they are repository secrets):
//   EDULEARN_BACKUP_DB_URL     postgresql://... connection string for the project (session pooler)
//   SUPABASE_URL               https://<ref>.supabase.co
//   SUPABASE_SERVICE_ROLE_KEY  server key, used only to read the private lesson-sources bucket
//   PG_BIN                     optional folder holding pg_dump/psql (defaults to PATH)
// Usage: node tools/ops/backup.mjs <output-folder>
import {mkdir, readFile, writeFile} from 'node:fs/promises';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {dirname, join} from 'node:path';

const out = process.argv[2];
const db = process.env.EDULEARN_BACKUP_DB_URL, url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const missing = [['EDULEARN_BACKUP_DB_URL', db], ['SUPABASE_URL', url], ['SUPABASE_SERVICE_ROLE_KEY', key]].filter(([, v]) => !v).map(([k]) => k);
if (!out) throw Error('Usage: node tools/ops/backup.mjs <output-folder>');
if (missing.length) { console.error(`Backup not configured: missing ${missing.join(', ')}. Add them as repository secrets.`); process.exit(2); }
const bin = name => process.env.PG_BIN ? join(process.env.PG_BIN, name) : name;
const redact = text => String(text).replace(/postgres(ql)?:\/\/[^\s]+/g, 'postgresql://***').replace(/password=\S+/gi, 'password=***');
function run(name, args) {
  const r = spawnSync(bin(name), args, {encoding: 'utf8', maxBuffer: 1 << 28, windowsHide: true, env: {...process.env, PGSSLMODE: process.env.PGSSLMODE ?? 'require'}});
  if (r.status !== 0) throw Error(`${name} failed: ${redact(r.stderr || r.stdout).slice(0, 500)}`);
  return r.stdout;
}
const query = sql => run('psql', ['--dbname', db, '--no-psqlrc', '--tuples-only', '--no-align', '--set', 'ON_ERROR_STOP=1', '--command', sql]).trim();
const sha256 = data => createHash('sha256').update(data).digest('hex');
await mkdir(join(out, 'storage'), {recursive: true});
const started = new Date().toISOString();

// 1. Database: application schemas with grants and policies; Auth user data for a platform restore;
//    a minimal user list so the restore check can satisfy foreign keys outside Supabase.
//    Row counts are taken before and after the dump; they are only trusted (and recorded for the
//    restore check) when both agree, so a write during the dump cannot produce a false manifest.
const countRows = () => query(`select coalesce(json_object_agg(t, n),'{}') from (select n.nspname||'.'||c.relname as t,
  (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text::int as n
  from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and n.nspname in ('public','private')) x`);
let tables, attempts = 0;
for (; attempts < 3 && !tables; attempts++) {
  const before = countRows();
  run('pg_dump', ['--dbname', db, '--format=custom', '--schema=public', '--schema=private', '--no-owner', '--file', join(out, 'database.dump')]);
  run('pg_dump', ['--dbname', db, '--data-only', '--schema=auth', '--table=auth.users', '--table=auth.identities', '--file', join(out, 'auth-data.sql')]);
  await writeFile(join(out, 'auth-users.json'), query(`select coalesce(json_agg(json_build_object('id',id,'email',email,'app_metadata',raw_app_meta_data) order by id),'[]') from auth.users`));
  if (before === countRows()) tables = JSON.parse(before);
  else if (attempts < 2) await new Promise(r => setTimeout(r, 30000));
}
if (!tables) throw Error('Data kept changing during three dump attempts; retry the backup at a quieter time.');

// 2. Expected security state for the restore check.
const rlsTables = Number(query(`select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and n.nspname in ('public','private') and c.relrowsecurity`));
const policies = Number(query(`select count(*) from pg_policies where schemaname in ('public','private')`));

// 3. Lesson files from the private bucket.
const headers = {apikey: key, Authorization: `Bearer ${key}`};
async function list(prefix = '') {
  const found = [];
  for (let offset = 0; ; offset += 1000) {
    const r = await fetch(`${url}/storage/v1/object/list/lesson-sources`, {method: 'POST', headers: {...headers, 'Content-Type': 'application/json'},
      body: JSON.stringify({prefix, limit: 1000, offset, sortBy: {column: 'name', order: 'asc'}})});
    if (!r.ok) throw Error(`Storage list failed: HTTP ${r.status}`);
    const items = await r.json();
    for (const item of items) { const path = prefix ? `${prefix}/${item.name}` : item.name; if (item.id) found.push(path); else found.push(...await list(path)); }
    if (items.length < 1000) return found;
  }
}
const files = [];
for (const path of await list()) {
  const r = await fetch(`${url}/storage/v1/object/lesson-sources/${path.split('/').map(encodeURIComponent).join('/')}`, {headers});
  if (!r.ok) throw Error(`Storage download failed for one object: HTTP ${r.status}`);
  const bytes = Buffer.from(await r.arrayBuffer()), local = join(out, 'storage', ...path.split('/'));
  await mkdir(dirname(local), {recursive: true}); await writeFile(local, bytes);
  files.push({path, bytes: bytes.length, sha256: sha256(bytes), contentType: r.headers.get('content-type')});
}

const manifest = {project: new URL(url).hostname.split('.')[0], started, finished: new Date().toISOString(),
  database: {format: 'pg_dump custom', schemas: ['public', 'private'], tables, rows: Object.values(tables).reduce((a, b) => a + b, 0), rlsTables, policies, dumpAttempts: attempts},
  auth: {users: JSON.parse(await readFile(join(out, 'auth-users.json'), 'utf8')).length, dataFile: 'auth-data.sql'},
  storage: {bucket: 'lesson-sources', objects: files.length, bytes: files.reduce((a, f) => a + f.bytes, 0), files},
  notCovered: ['Auth settings (SMTP, redirect allowlist, token lifetimes)', 'Edge Function secrets', 'Hosting configuration (kept in work/)', 'Function code (in Git)']};
await writeFile(join(out, 'manifest.json'), JSON.stringify(manifest, null, 2));
console.log(JSON.stringify({backup: 'complete', project: manifest.project, tables: Object.keys(tables).length, rows: manifest.database.rows,
  policies, authUsers: manifest.auth.users, files: files.length}));
