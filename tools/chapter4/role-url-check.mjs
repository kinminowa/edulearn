// ST-19: a teacher account opens the admin portal by typing its address (live, headless Chrome).
// Signs in with the synthetic demo teacher, opens /admin/, records what is shown, then signs out.
// No data is changed. Credentials are read from the ignored demo-accounts file and never printed.
// Usage: node tools/chapter4/role-url-check.mjs <demo-accounts.json> <evidence folder>
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { launch, sleep, CHROME } from './cdp.mjs';

const SITE = 'https://edulearn-students-6f82.web.app';
const [accountsFile, outDir = '.'] = process.argv.slice(2);
mkdirSync(outDir, { recursive: true });
const teacher = JSON.parse(readFileSync(accountsFile, 'utf8')).staff.find(s => s.role === 'teacher');
const browser = await launch(CHROME, 9421);
const p = await browser.page();
let apikey = null; const adminCalls = [];
browser.on(m => {
  if (m.sessionId !== p.sessionId) return;
  if (m.method === 'Network.requestWillBeSent') {
    const h = m.params.request.headers; if (h.apikey) apikey = h.apikey;
    if (/\/rest\/v1\/rpc\/|\/functions\/v1\//.test(m.params.request.url)) adminCalls.push(m.params.request.url.replace(/^https:\/\/[^/]+/, ''));
  }
});
await p.s('Emulation.setDeviceMetricsOverride', { width: 1366, height: 768, deviceScaleFactor: 1, mobile: false });
const waitInputs = async () => { for (let i = 0; i < 60 && !(await p.eval("document.querySelectorAll('input').length >= 2")); i++) await sleep(250); };
const center = async sel => { for (let i = 0; i < 40; i++) { const r = await p.eval(`(() => { const e = document.querySelector(${JSON.stringify(sel)}); if (!e) return null; const b = e.getBoundingClientRect(); return b.width ? [b.x + b.width / 2, b.y + b.height / 2] : null; })()`); if (r) return r; await sleep(250); } throw new Error('missing ' + sel); };
const text = () => p.eval("document.body.innerText.replace(/\\s+/g, ' ').trim()");

// 1. Sign in to the teacher portal as the demo teacher.
await p.s('Page.navigate', { url: `${SITE}/teacher/` }); await waitInputs();
await p.click(...await center('input:not([type="password"])')); await sleep(200); await p.type(teacher.email);
await p.click(...await center('input[type="password"]')); await sleep(200); await p.type(teacher.password);
await p.key('Enter', 'Enter', 13);
let signedIn = false;
for (let i = 0; i < 60 && !signedIn; i++) { await sleep(500); signedIn = (await p.eval("document.querySelectorAll('input[type=password]').length === 0")) && (await text()).length > 0; }
await sleep(2500);
writeFileSync(join(outDir, 'ST-19-1-teacher-signed-in.png'), await p.screenshot());
const teacherText = await text();

// 2. In the same browser, type the admin portal address.
adminCalls.length = 0;
await p.s('Page.navigate', { url: `${SITE}/admin/` });
await sleep(9000);
writeFileSync(join(outDir, 'ST-19-2-admin-url-as-teacher.png'), await p.screenshot());
const adminText = await text();
const adminUrl = await p.eval('location.href');
// The admin portal sends non-admins to /admin/not-authorized ("This account isn't an administrator").
const refused = /\/admin\/not-authorized/.test(adminUrl) && /isn.t an administrator|can.t open the admin website/i.test(adminText);
const dashboardShown = !refused;

// 3. Sign out (end the session on the server).
let signedOut = 'not attempted';
const token = await p.eval("(() => { for (const k of Object.keys(localStorage)) if (/^sb-.*-auth-token$/.test(k)) { try { return JSON.parse(localStorage.getItem(k)).access_token; } catch {} } return null; })()");
if (token && apikey) {
  const r = await fetch('https://lxehcxtccgjlhzovsuzz.supabase.co/auth/v1/logout?scope=local', { method: 'POST', headers: { apikey, authorization: `Bearer ${token}` } });
  signedOut = `HTTP ${r.status}`;
}
browser.close();
const result = { checkedAt: new Date().toISOString(), browser: browser.version, account: 'synthetic demo teacher (@edulearn.test)',
  teacherSignedIn: signedIn, teacherPageStart: teacherText.slice(0, 160),
  adminUrl, adminPageText: adminText.slice(0, 300), adminDashboardShown: dashboardShown, refused,
  backendCallsFromAdminPage: adminCalls, signedOut, pass: signedIn && refused };
writeFileSync(join(outDir, 'ST-19-role-url.json'), JSON.stringify(result, null, 2));
console.log(JSON.stringify({ ...result, teacherPageStart: undefined }, null, 1));
console.log(`ST-19 ${result.pass ? 'PASS' : 'FAIL / CHECK SCREENSHOTS'}`);
