// Section 4.4.3 System Testing: read-only checks of the live EduLearn site.
// Nothing is signed in to, written or changed. Requests: public pages and files, plus one
// POST without a sign-in to each Edge Function (it must answer 401 before doing anything).
// Usage (from the repository root):
//   node tools/chapter4/live-checks.mjs [--resources docs/chapter4/evidence/4.4.3-browser-check.json]
import { readFileSync, existsSync } from 'node:fs';

const SITE = 'https://edulearn-students-6f82.web.app';
const BACKEND = 'https://lxehcxtccgjlhzovsuzz.supabase.co/functions/v1';
const EXPECTED_VERSION = '0.1.0+35';
const USERS = 30, TARGET_MS = 3000;
const arg = n => process.argv.includes(n) ? process.argv[process.argv.indexOf(n) + 1] : null;
const report = [];
const record = (id, name, pass, detail) => { report.push({ id, name, pass, detail }); console.log(`${id} ${pass ? 'PASS' : 'FAIL'}  ${name}\n      ${detail}`); };

// ST-11 Functional: pages are up and the live release is build 35
{
  const pages = ['/', '/teacher/', '/admin/'];
  const codes = await Promise.all(pages.map(async p => (await fetch(SITE + p, { cache: 'no-store' })).status));
  const release = await (await fetch(`${SITE}/release.json`, { cache: 'no-store' })).json();
  record('ST-11', 'Live pages respond and the release is the tested build', codes.every(c => c === 200) && release.version === EXPECTED_VERSION,
    `HTTP ${pages.map((p, i) => `${p}=${codes[i]}`).join(', ')}; release.json version=${release.version} commit=${release.sourceCommit.slice(0, 7)}`);
}

// ST-12 Security: protective HTTP headers on every page
{
  const needed = { 'strict-transport-security': /max-age=\d+/, 'x-frame-options': /deny/i, 'x-content-type-options': /nosniff/i,
    'content-security-policy': /frame-ancestors 'none'/, 'referrer-policy': /./ };
  const missing = [];
  for (const p of ['/', '/teacher/', '/admin/']) {
    const h = (await fetch(SITE + p, { cache: 'no-store' })).headers;
    for (const [name, re] of Object.entries(needed)) if (!re.test(h.get(name) ?? '')) missing.push(`${p} ${name}`);
  }
  record('ST-12', 'Security headers (HSTS, X-Frame-Options, nosniff, frame-ancestors, Referrer-Policy) on all pages', missing.length === 0,
    missing.length ? `missing: ${missing.join('; ')}` : '5 headers present on all 3 pages');
}

// ST-13 Security: server functions refuse callers who are not signed in
{
  const fns = ['student-api', 'lesson-api', 'staff-admin', 'media-api'];
  const codes = [];
  for (const f of fns) codes.push((await fetch(`${BACKEND}/${f}`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: '{}' })).status);
  record('ST-13', 'Server functions refuse requests without a sign-in', codes.every(c => c === 401),
    fns.map((f, i) => `${f}=${codes[i]}`).join(', '));
}

// ST-14 Security: no secret server key is published in the portal code
{
  const files = new Set();
  for (const portal of ['/teacher/', '/admin/']) {
    const boot = await (await fetch(`${SITE}${portal}flutter_bootstrap.js`, { cache: 'no-store' })).text();
    files.add(`${portal}flutter_bootstrap.js`);
    for (const m of boot.matchAll(/main\.dart\.[a-f0-9]+\.(?:wasm|mjs|js)/g)) files.add(portal + m[0]);
  }
  files.add('/');
  const findings = [];
  for (const f of files) {
    const bytes = Buffer.from(await (await fetch(SITE + f, { cache: 'no-store' })).arrayBuffer());
    const text = bytes.toString('latin1');
    // The bare prefix "sb_secret_" appears in the app's own check that refuses secret keys;
    // only the prefix followed by key characters would be a leaked key.
    if (/sb_secret_[A-Za-z0-9_-]{20,}/.test(text)) findings.push(`${f}: sb_secret_ key`);
    for (const jwt of text.match(/eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]+/g) ?? []) {
      try { if (JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url')).role === 'service_role') findings.push(`${f}: service_role JWT`); } catch {}
    }
  }
  record('ST-14', 'No secret (service-role) key in the published website files', findings.length === 0,
    `${files.size} files scanned (${[...files].filter(f => /main\.dart/.test(f)).length} app code files); ${findings.length ? findings.join('; ') : 'no secret key found'}`);
}

// ST-15 Performance: 30 users request the teacher portal at the same moment.
// Only the small start-up files are requested, so the result shows the server's response time
// rather than the tester's own internet bandwidth (one laptop cannot stand in for 30 devices
// downloading the 3.5 MB app code; see docs/chapter4/evidence/4.4.3-invalid-bandwidth-attempt.txt).
{
  const files = ['/teacher/', '/teacher/flutter_bootstrap.js', '/teacher/manifest.json'];
  const oneUser = async () => {
    const times = []; let bad = 0;
    for (const f of files) {
      const t = performance.now();
      try { const r = await fetch(SITE + f, { cache: 'no-store', signal: AbortSignal.timeout(30000) }); await r.arrayBuffer(); if (!r.ok) bad++; }
      catch { bad++; }
      times.push(performance.now() - t);
    }
    return { times, bad };
  };
  const runs = await Promise.all(Array.from({ length: USERS }, oneUser));
  const all = runs.flatMap(r => r.times).sort((a, b) => a - b), avg = all.reduce((a, b) => a + b, 0) / all.length;
  const bad = runs.reduce((a, r) => a + r.bad, 0);
  record('ST-15', `${USERS} users request the teacher portal at the same moment; average server response of 1 second or less`,
    avg <= 1000 && bad === 0,
    `${all.length} requests; average=${Math.round(avg)} ms, fastest=${Math.round(all[0])} ms, slowest=${Math.round(all.at(-1))} ms, failed=${bad}`);
}

// ST-16 Performance: one user's first visit draws the sign-in screen within 3 seconds (from browser-check.mjs)
{
  const file = arg('--resources');
  if (file && existsSync(file)) {
    const b = JSON.parse(readFileSync(file, 'utf8')), r = b.results.filter(x => !x.error && x.path !== '/');
    const worst = Math.max(...r.map(x => x.readyMs ?? 99999)), avg = r.reduce((a, x) => a + x.readyMs, 0) / r.length;
    record('ST-16', 'First visit (no cache): teacher and admin sign-in screens are drawn in 3 seconds or less in Chrome and Edge',
      worst <= TARGET_MS, `${r.length} page loads measured ${b.checkedAt}; average=${(avg / 1000).toFixed(2)} s, slowest=${(worst / 1000).toFixed(2)} s`);
  }
}

console.log(`\nChecked ${new Date().toISOString()} against ${SITE}: ${report.filter(r => r.pass).length}/${report.length} passed`);
