// Connects the email scheduler to the notify-email function for one Supabase project.
// Generates a random dispatch secret, stores it as the EDULEARN_DISPATCH_SECRET Edge secret,
// and saves it with the function URL in private.notification_dispatch. Prints no secret.
//
// Usage: node tools/ops/wire-notify-dispatch.mjs <linked-supabase-workdir> <supabase-cli.js>
// The workdir must be linked (supabase link) to the target project.
import {readFile, writeFile, unlink} from 'node:fs/promises';
import {spawnSync} from 'node:child_process';
import {randomBytes} from 'node:crypto';
import {join} from 'node:path';

const [workdir, cli] = process.argv.slice(2);
if (!workdir || !cli) {
  console.error('Usage: node wire-notify-dispatch.mjs <linked-supabase-workdir> <supabase-cli.js>');
  process.exit(2);
}
const ref = (await readFile(join(workdir, 'supabase/.temp/project-ref'), 'utf8')).trim();
if (!/^[a-z0-9]{20}$/.test(ref)) throw new Error('The workdir is not linked to a Supabase project.');
console.log(`Project: ${ref}`);
const secret = randomBytes(32).toString('hex');
const run = args => spawnSync(process.execPath, [cli, ...args], {cwd: workdir, encoding: 'utf8', timeout: 120000, windowsHide: true});
const hide = text => String(text ?? '').replaceAll(secret, '***').slice(0, 400);

const envFile = join(workdir, `.dispatch-${process.pid}.env`);
await writeFile(envFile, `EDULEARN_DISPATCH_SECRET=${secret}\n`, {mode: 0o600});
let r;
try { r = run(['secrets', 'set', '--env-file', envFile, '--project-ref', ref, '--workdir', workdir]); }
finally { await unlink(envFile); }
if (r.status !== 0) { console.error('Setting the Edge secret failed:', hide(r.stderr || r.stdout)); process.exit(1); }
console.log('Edge secret EDULEARN_DISPATCH_SECRET: set');

const sqlFile = join(workdir, `.dispatch-${process.pid}.sql`);
await writeFile(sqlFile, `insert into private.notification_dispatch(id,url,secret)
  values ('default','https://${ref}.supabase.co/functions/v1/notify-email','${secret}')
  on conflict (id) do update set url=excluded.url, secret=excluded.secret;
select count(*)::int as dispatch_rows from private.notification_dispatch;`, {mode: 0o600});
try { r = run(['db', 'query', '--linked', '--file', sqlFile, '--workdir', workdir, '--output-format', 'json']); }
finally { await unlink(sqlFile); }
if (r.status !== 0) { console.error('Saving the dispatch row failed:', hide(r.stderr || r.stdout)); process.exit(1); }
console.log('Scheduler connected (private.notification_dispatch). Queued emails go out within a minute once SMTP secrets are set.');
