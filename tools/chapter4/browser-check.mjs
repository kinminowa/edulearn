// Section 4.4.3 System Testing: compatibility and page-load checks in real browsers.
// Opens the live landing page, teacher portal and admin portal in headless Google Chrome and
// Microsoft Edge (fresh profile = first visit), at desktop (1366x768) and phone (390x844) sizes.
// It only loads the public sign-in pages. It does not sign in or change anything.
// Usage (from the repository root):  node tools/chapter4/browser-check.mjs [--out file.json]
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const SITE = 'https://edulearn-students-6f82.web.app';
const PAGES = [['Landing page', '/'], ['Teacher portal', '/teacher/'], ['Admin portal', '/admin/']];
const SIZES = [['Desktop', 1366, 768, false], ['Phone', 390, 844, true]];
const BROWSERS = [
  ['Google Chrome', ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe']],
  ['Microsoft Edge', ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe']],
];
const out = process.argv.includes('--out') ? process.argv[process.argv.indexOf('--out') + 1] : null;
const sleep = ms => new Promise(r => setTimeout(r, ms));

async function cdp(wsUrl) {
  const ws = new WebSocket(wsUrl); let id = 0; const waiting = new Map(), listeners = [];
  await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = fail; });
  ws.onmessage = m => { const msg = JSON.parse(m.data);
    if (msg.id && waiting.has(msg.id)) { waiting.get(msg.id)(msg); waiting.delete(msg.id); }
    else listeners.forEach(l => l(msg)); };
  return { send: (method, params = {}, sessionId) => new Promise(r => { const n = ++id; waiting.set(n, r); ws.send(JSON.stringify({ id: n, method, params, sessionId })); }),
    on: fn => listeners.push(fn), close: () => ws.close() };
}

async function checkPage(c, name, path, [sizeName, width, height, mobile]) {
  const { result: { targetId } } = await c.send('Target.createTarget', { url: 'about:blank' });
  const { result: { sessionId } } = await c.send('Target.attachToTarget', { targetId, flatten: true });
  const errors = [];
  c.on(m => { if (m.sessionId !== sessionId) return;
    if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description?.split('\n')[0] ?? 'exception');
    if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') errors.push(m.params.entry.text.slice(0, 160)); });
  for (const d of ['Page.enable', 'Runtime.enable', 'Log.enable', 'Network.enable']) await c.send(d, {}, sessionId);
  await c.send('Network.setCacheDisabled', { cacheDisabled: true }, sessionId); // first visit, no cache
  await c.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: mobile ? 3 : 1, mobile }, sessionId);
  await c.send('Page.addScriptToEvaluateOnNewDocument', { source:
    "window.__firstFrame=null;window.addEventListener('flutter-first-frame',()=>{window.__firstFrame=performance.now()});" }, sessionId);
  await c.send('Page.navigate', { url: SITE + path }, sessionId);
  const started = Date.now(); let state;
  while (Date.now() - started < 30000) {
    await sleep(250);
    const r = await c.send('Runtime.evaluate', { returnByValue: true, expression: `(() => { const n = performance.getEntriesByType('navigation')[0];
      return { load: n && n.loadEventEnd > 0 ? n.loadEventEnd : null, firstFrame: window.__firstFrame,
        flutter: !!document.querySelector('flutter-view, flt-glass-pane'), title: document.title,
        overflowX: document.documentElement.scrollWidth > innerWidth + 1,
        resources: performance.getEntriesByType('resource').map(e => e.name) }; })()` }, sessionId);
    state = r.result?.result?.value;
    if (state?.load && (path === '/' || state.firstFrame)) break;
  }
  await c.send('Target.closeTarget', { targetId });
  const flutterApp = path !== '/';
  const ready = flutterApp ? state?.firstFrame : state?.load;
  return { browser: null, page: name, path, size: sizeName, width,
    loadEventMs: state?.load ? Math.round(state.load) : null,
    readyMs: ready ? Math.round(ready) : null, // time until the page (or the Flutter sign-in screen) was first drawn
    rendered: flutterApp ? !!(state?.flutter && state?.firstFrame) : !!state?.load,
    horizontalScroll: state?.overflowX ?? null, consoleErrors: errors, title: state?.title,
    resources: (state?.resources ?? []).filter(u => u.startsWith(SITE)) };
}

const results = [];
for (const [browser, paths] of BROWSERS) {
  const exe = paths.find(existsSync);
  if (!exe) { results.push({ browser, error: 'not installed' }); continue; }
  const profile = mkdtempSync(join(tmpdir(), 'edulearn-ch4-'));
  const port = 9300 + results.length;
  const proc = spawn(exe, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check', 'about:blank'], { stdio: 'ignore' });
  let version;
  for (let i = 0; i < 40 && !version; i++) { await sleep(250); try { version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json(); } catch {} }
  const c = await cdp(version.webSocketDebuggerUrl);
  for (const [name, path] of PAGES) for (const size of SIZES) {
    const r = await checkPage(c, name, path, size); r.browser = `${browser} ${version.Browser.split('/')[1]}`; results.push(r);
    console.log(`${r.browser.padEnd(22)} ${name.padEnd(15)} ${size[0].padEnd(8)} rendered=${r.rendered} ready_ms=${r.readyMs} load_ms=${r.loadEventMs} hscroll=${r.horizontalScroll} console_errors=${r.consoleErrors.length}`);
  }
  c.close(); proc.kill(); await sleep(500);
  try { rmSync(profile, { recursive: true, force: true }); } catch {}
}
const ok = results.filter(r => !r.error);
const avg = ok.reduce((a, r) => a + (r.readyMs ?? 99999), 0) / ok.length;
console.log(`SUMMARY checks=${ok.length} all_rendered=${ok.every(r => r.rendered)} no_console_errors=${ok.every(r => r.consoleErrors.length === 0)} average_ready_ms=${Math.round(avg)} max_ready_ms=${Math.max(...ok.map(r => r.readyMs ?? 99999))}`);
if (out) writeFileSync(out, JSON.stringify({ checkedAt: new Date().toISOString(), site: SITE, results }, null, 2));
