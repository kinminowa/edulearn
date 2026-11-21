// ST-18: SQL injection typed into the live teacher and admin sign-in forms (headless Chrome).
// Each attempt is one failed sign-in. No account is created, read or changed.
// Usage (from the repository root): node tools/chapter4/login-injection-check.mjs <evidence folder>
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { launch, sleep, CHROME } from './cdp.mjs';

const SITE = 'https://edulearn-students-6f82.web.app';
const outDir = process.argv[2] ?? '.';
mkdirSync(outDir, { recursive: true });
const ATTEMPTS = [
  { email: "' OR '1'='1", password: "' OR '1'='1" },
  { email: "admin@edulearn.test' --", password: "x' OR 1=1 --" },
];
const browser = await launch(CHROME, 9411);
const results = [];
for (const portal of ['/teacher/', '/admin/']) for (const [n, attempt] of ATTEMPTS.entries()) {
  const p = await browser.page();
  const auth = [], methods = {};
  browser.on(m => {
    if (m.sessionId !== p.sessionId) return;
    if (m.method === 'Network.requestWillBeSent' && m.params.request.url.includes('/auth/v1/token'))
      methods[m.params.requestId] = m.params.request.method;
    // Count only the real sign-in request (POST), not the browser's CORS preflight (OPTIONS).
    if (m.method === 'Network.responseReceived' && m.params.response.url.includes('/auth/v1/token') && methods[m.params.requestId] === 'POST')
      auth.push(m.params.response.status);
  });
  await p.s('Emulation.setDeviceMetricsOverride', { width: 1366, height: 768, deviceScaleFactor: 1, mobile: false });
  await p.s('Page.navigate', { url: SITE + portal });
  for (let i = 0; i < 60 && !(await p.eval("document.querySelectorAll('input').length >= 2")); i++) await sleep(250);
  const rect = async sel => {
    for (let i = 0; i < 40; i++) {
      const r = await p.eval(`(() => { const e = document.querySelector(${JSON.stringify(sel)}); if (!e) return null; const r = e.getBoundingClientRect(); return r.width ? [r.x + r.width / 2, r.y + r.height / 2] : null; })()`);
      if (r) return r; await sleep(250);
    }
    throw new Error(`not found on page: ${sel}; page has ${await p.eval("JSON.stringify({url: location.href, inputs: [...document.querySelectorAll('input')].map(i => [i.type, i.getAttribute('aria-label')])})")}`);
  };
  await p.click(...await rect('input:not([type="password"])')); await sleep(200); await p.type(attempt.email);
  await p.click(...await rect('input[type="password"]')); await sleep(200); await p.type(attempt.password);
  const typed = await p.eval("[...document.querySelectorAll('input')].map(i => i.value)");
  const button = await p.eval(`(() => { const b = [...document.querySelectorAll('[role=button]')].find(e => (e.getAttribute('aria-label') || e.textContent).trim() === 'Sign in'); const r = b.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()`);
  await p.click(...button);
  for (let i = 0; i < 20 && auth.length === 0; i++) await sleep(250);
  await sleep(1500);
  const errorShown = await p.eval("/Check your email and password|Enter a valid email|not approved|Invalid/i.test(document.body.innerText)");
  const page = await p.eval("({ url: location.href, text: document.body.innerText.replace(/\\s+/g, ' ').slice(0, 400), stillOnSignIn: document.querySelectorAll('input[type=password]').length > 0 })");
  const shot = `ST-18-${portal.replace(/\//g, '')}-attempt${n + 1}.png`;
  writeFileSync(join(outDir, shot), await p.screenshot());
  const r = { portal, attempt: n + 1, typedEmail: typed[0], typedPassword: typed[1], authResponses: auth, stillOnSignIn: page.stillOnSignIn,
    url: page.url, visibleText: page.text, screenshot: shot,
    errorShown,
    outcome: auth.length ? `sign-in service answered ${auth.join(',')}` : 'blocked by the form before sending',
    // Rejected by the server (4xx) or blocked by the form; in both cases the user stays on sign-in with an error.
    pass: page.stillOnSignIn && errorShown && auth.every(s => s >= 400 && s < 500) };
  results.push(r);
  console.log(`${r.pass ? 'PASS' : 'FAIL'} ${portal} attempt ${n + 1}: typed=${JSON.stringify(typed)} ${r.outcome} error_shown=${errorShown} still_on_sign_in=${page.stillOnSignIn} screenshot=${shot}`);
  await p.s('Target.closeTarget', { targetId: p.targetId });
}
browser.close();
writeFileSync(join(outDir, 'ST-18-login-injection.json'), JSON.stringify({ checkedAt: new Date().toISOString(), browser: browser.version, results }, null, 2));
console.log(`ST-18 ${results.every(r => r.pass) ? 'PASS' : 'FAIL'}: ${results.filter(r => r.pass).length}/${results.length} attempts rejected`);
