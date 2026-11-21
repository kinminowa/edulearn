// ST-20 (Android part): the live landing page and portals in Chrome for Android, driven through
// Chrome's remote debugging (adb forward tcp:9555 localabstract:chrome_devtools_remote).
// Only public pages are opened; text is typed into the sign-in field but nothing is submitted.
// Usage: node tools/chapter4/android-chrome-check.mjs <evidence folder> [port]
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';

const outDir = process.argv[2] ?? '.', port = process.argv[3] ?? '9555';
mkdirSync(outDir, { recursive: true });
const SITE = 'https://edulearn-students-6f82.web.app';
const sleep = ms => new Promise(r => setTimeout(r, ms));
const version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json();
const target = (await (await fetch(`http://127.0.0.1:${port}/json/list`)).json()).find(t => t.type === 'page');
const ws = new WebSocket(target.webSocketDebuggerUrl); let id = 0; const waiting = new Map(); const errors = [];
await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = fail; });
ws.onmessage = m => { const msg = JSON.parse(m.data);
  if (msg.id && waiting.has(msg.id)) { waiting.get(msg.id)(msg); waiting.delete(msg.id); return; }
  if (msg.method === 'Runtime.exceptionThrown') errors.push(msg.params.exceptionDetails.exception?.description?.split('\n')[0] ?? 'exception');
  if (msg.method === 'Log.entryAdded' && msg.params.entry.level === 'error') errors.push(msg.params.entry.text.slice(0, 160)); };
const send = (method, params = {}) => new Promise(r => { const n = ++id; waiting.set(n, r); ws.send(JSON.stringify({ id: n, method, params })); });
const evaluate = async e => (await send('Runtime.evaluate', { expression: e, returnByValue: true })).result?.result?.value;
for (const d of ['Page.enable', 'Runtime.enable', 'Log.enable', 'Network.enable']) await send(d);
await send('Page.addScriptToEvaluateOnNewDocument', { source: "window.__ff=null;addEventListener('flutter-first-frame',()=>{window.__ff=performance.now()});" });

const results = [];
for (const [name, path] of [['Landing page', '/'], ['Teacher portal', '/teacher/'], ['Admin portal', '/admin/']]) {
  errors.length = 0;
  await send('Network.clearBrowserCache'); await send('Network.setCacheDisabled', { cacheDisabled: true }); // first visit
  await send('Page.navigate', { url: SITE + path });
  let s;
  for (let i = 0; i < 120; i++) {
    await sleep(250);
    s = await evaluate(`({ load: (performance.getEntriesByType('navigation')[0]||{}).loadEventEnd || 0, ff: window.__ff,
      inputs: document.querySelectorAll('input').length, flutter: !!document.querySelector('flutter-view, flt-glass-pane'),
      w: innerWidth, sw: document.documentElement.scrollWidth })`);
    if (s?.load && (path === '/' || (s.ff && s.inputs >= 2))) break;
  }
  let typed = null;
  if (path !== '/' && s?.inputs >= 2) {
    await evaluate("document.querySelector('input:not([type=\"password\"])').focus()"); await sleep(400);
    await send('Input.insertText', { text: 'android.check@example.test' }); await sleep(400);
    typed = await evaluate("document.querySelector('input:not([type=\"password\"])').value");
  }
  await sleep(800);
  const shot = `ST-20-android-chrome-${path.replace(/\//g, '') || 'landing'}.png`;
  writeFileSync(join(outDir, shot), Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).result.data, 'base64'));
  const isApp = path !== '/';
  const r = { browser: version.Browser + ' (Android emulator)', page: name, viewportWidth: s?.w,
    readyMs: Math.round(isApp ? s?.ff ?? -1 : s?.load ?? -1), rendered: isApp ? !!(s?.flutter && s?.ff) : !!s?.load,
    horizontalScroll: s ? s.sw > s.w + 1 : null, signInFieldAcceptsTyping: isApp ? typed === 'android.check@example.test' : null,
    consoleErrors: [...errors], screenshot: shot };
  r.pass = r.rendered && !r.horizontalScroll && r.consoleErrors.length === 0 && (r.signInFieldAcceptsTyping ?? true);
  results.push(r);
  console.log(`${r.pass ? 'PASS' : 'FAIL'} ${r.browser} ${name.padEnd(15)} width=${r.viewportWidth} ready_ms=${r.readyMs} hscroll=${r.horizontalScroll} typing=${r.signInFieldAcceptsTyping} console_errors=${r.consoleErrors.length}${r.consoleErrors.length ? ' ' + JSON.stringify(r.consoleErrors) : ''}`);
}
ws.close();
writeFileSync(join(outDir, 'ST-20-android-chrome.json'), JSON.stringify({ checkedAt: new Date().toISOString(), userAgent: version['User-Agent'], results }, null, 2));
console.log(`ST-20 Android Chrome: ${results.filter(r => r.pass).length}/${results.length} passed`);
