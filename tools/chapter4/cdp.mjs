// Small Chrome DevTools Protocol helper for the Chapter 4 browser checks (no extra packages).
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
export const sleep = ms => new Promise(r => setTimeout(r, ms));
export const CHROME = ['C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe'];
export const EDGE = ['C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe'];
export async function launch(paths, port = 9400) {
  const exe = paths.find(existsSync); if (!exe) throw new Error('browser not installed');
  const profile = mkdtempSync(join(tmpdir(), 'edulearn-ch4-'));
  const proc = spawn(exe, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check', '--window-size=1366,768', 'about:blank'], { stdio: 'ignore' });
  let version; for (let i = 0; i < 60 && !version; i++) { await sleep(250); try { version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json(); } catch {} }
  const ws = new WebSocket(version.webSocketDebuggerUrl); let id = 0; const waiting = new Map(), listeners = [];
  await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = fail; });
  ws.onmessage = m => { const msg = JSON.parse(m.data); if (msg.id && waiting.has(msg.id)) { waiting.get(msg.id)(msg); waiting.delete(msg.id); } else listeners.forEach(l => l(msg)); };
  const send = (method, params = {}, sessionId) => new Promise(r => { const n = ++id; waiting.set(n, r); ws.send(JSON.stringify({ id: n, method, params, sessionId })); });
  return { version: version.Browser, send, on: fn => listeners.push(fn),
    async page() { const { result: { targetId } } = await send('Target.createTarget', { url: 'about:blank' });
      const { result: { sessionId } } = await send('Target.attachToTarget', { targetId, flatten: true });
      const s = (m, p = {}) => send(m, p, sessionId);
      for (const d of ['Page.enable', 'Runtime.enable', 'Network.enable', 'Log.enable']) await s(d);
      return { s, sessionId, targetId,
        eval: async expr => (await s('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true })).result?.result?.value,
        click: async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await s('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); },
        type: async text => s('Input.insertText', { text }),
        key: async (key, code, keyCode) => { for (const type of ['keyDown', 'keyUp']) await s('Input.dispatchKeyEvent', { type, key, code, windowsVirtualKeyCode: keyCode }); },
        screenshot: async () => Buffer.from((await s('Page.captureScreenshot', { format: 'png' })).result.data, 'base64') }; },
    close() { ws.close(); proc.kill(); setTimeout(() => { try { rmSync(profile, { recursive: true, force: true }); } catch {} }, 1500); } };
}
