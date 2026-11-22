// Real-browser sign-in check for the teacher and admin portals.
//
// File hashes alone cannot show that a portal starts: a build without its asset manifests
// passed every hash check while the live page stayed blank. This opens each portal in
// headless Chrome, waits for the sign-in form, signs in with a labelled test account and
// waits for the signed-in shell. It only signs in; it never creates or changes data.
//
// Chrome is driven through its DevTools protocol with Node's built-in WebSocket, so the
// release tools keep no npm dependencies.
//
// CLI (any deployment, e.g. local QA builds):
//   node tools/portal-sign-in.mjs [--teacher URL] [--admin URL] [--accounts FILE]
// Defaults: the live /teacher/ and /admin/ portals and work/edulearn-demo-accounts.json.
import {spawn} from 'node:child_process';
import {access, mkdtemp, readFile, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

export const liveSite = 'https://edulearn-students-6f82.web.app';
export const defaultAccountsFile = fileURLToPath(new URL('../work/edulearn-demo-accounts.json', import.meta.url));

export const chromeCandidates = [
  process.env.CHROME_PATH,
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome',
  '/usr/bin/google-chrome-stable',
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].filter(Boolean);

export async function findChrome(candidates = chromeCandidates) {
  for (const path of candidates) {
    try { await access(path); return path; } catch { /* try the next one */ }
  }
  throw Error('Chrome was not found; set CHROME_PATH to the browser executable');
}

export function devToolsUrl(stderr) {
  return /DevTools listening on (ws:\/\/\S+)/.exec(stderr)?.[1] ?? null;
}

// Only dedicated, clearly labelled test accounts may be used against any deployment.
export function staffAccount(accounts, role) {
  const staff = accounts?.staff?.find(entry => entry.role === role);
  if (!staff?.email || !staff?.password) throw Error(`No ${role} test account in the accounts file`);
  if (!/@edulearn\.test$/i.test(staff.email)) throw Error(`The ${role} account is not a labelled @edulearn.test account`);
  return staff;
}

// Labels that exist only inside the signed-in portal shell.
const signedInLabel = /^(Sign out|Show navigation|Hide navigation)$/;

// Classifies one probe of the page (see probeSource).
export function pageState(probe) {
  if (!probe?.flutter) return 'loading';
  if (probe.password && probe.user) return 'sign-in';
  if (!probe.password && probe.labels.some(label => signedInLabel.test(label))) return 'signed-in';
  return 'loading';
}

// Runs inside the page: turns on Flutter's accessibility tree (which renders real <input>
// elements for text fields) and reports the form fields and visible labels.
const probeSource = `(() => {
  document.querySelector('flt-semantics-placeholder')?.click();
  const centre = element => { const r = element.getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2}; };
  const inputs = [...document.querySelectorAll('input, textarea')].filter(i => { const r = i.getBoundingClientRect(); return r.width > 0 && r.height > 0; });
  const password = inputs.find(i => i.type === 'password');
  const user = inputs.find(i => i !== password && i.type !== 'password');
  const labels = [...document.querySelectorAll('flt-semantics, flt-semantics span, [data-sign-in-label]')]
    .map(e => (e.getAttribute('aria-label') || [...e.childNodes].filter(n => n.nodeType === 3).map(n => n.textContent).join(' ')).trim())
    .filter(Boolean).slice(0, 300);
  return {flutter: !!document.querySelector('flutter-view, flt-glass-pane'), user: user ? centre(user) : null, password: password ? centre(password) : null, labels};
})()`;

class DevTools {
  constructor(socket) {
    this.socket = socket; this.nextId = 0; this.pending = new Map(); this.listeners = new Set();
    socket.addEventListener('message', event => {
      const message = JSON.parse(event.data);
      const waiting = message.id && this.pending.get(message.id);
      if (waiting) {
        this.pending.delete(message.id);
        message.error ? waiting.reject(Error(message.error.message)) : waiting.resolve(message.result);
      } else for (const listener of this.listeners) listener(message);
    });
  }
  static async connect(url) {
    const socket = new WebSocket(url);
    await new Promise((resolve, reject) => {
      socket.addEventListener('open', resolve, {once: true});
      socket.addEventListener('error', () => reject(Error('Could not connect to Chrome')), {once: true});
    });
    return new DevTools(socket);
  }
  send(method, params = {}, sessionId) {
    const id = ++this.nextId;
    this.socket.send(JSON.stringify({id, method, params, ...(sessionId ? {sessionId} : {})}));
    return new Promise((resolve, reject) => this.pending.set(id, {resolve, reject}));
  }
  close() { this.socket.close(); }
}

async function launchChrome(path) {
  const profile = await mkdtemp(join(tmpdir(), 'edulearn-sign-in-'));
  const args = ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`,
    '--no-first-run', '--no-default-browser-check', '--disable-extensions', '--window-size=1440,1000'];
  // Hosted Linux CI runners cannot start Chrome's sandbox; only our own portals are loaded.
  if (process.platform === 'linux') args.push('--no-sandbox');
  const chrome = spawn(path, [...args, 'about:blank'], {stdio: ['ignore', 'ignore', 'pipe']});
  let stderr = '';
  const url = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(Error('Chrome did not start within 30 s')), 30000);
    chrome.stderr.on('data', chunk => {
      stderr += chunk;
      const found = devToolsUrl(stderr);
      if (found) { clearTimeout(timer); resolve(found); }
    });
    chrome.on('exit', code => { clearTimeout(timer); reject(Error(`Chrome exited early (${code})`)); });
  });
  const close = async () => {
    if (chrome.exitCode === null) {
      const exited = new Promise(resolve => chrome.once('exit', resolve));
      chrome.kill();
      await Promise.race([exited, new Promise(resolve => setTimeout(resolve, 5000))]);
    }
    await rm(profile, {recursive: true, force: true, maxRetries: 5, retryDelay: 200}).catch(() => {});
  };
  return {url, close};
}

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

async function signInOnce(devtools, {name, url, account, loadTimeoutMs, signInTimeoutMs}) {
  const {browserContextId} = await devtools.send('Target.createBrowserContext'); // isolated storage per portal
  const {targetId} = await devtools.send('Target.createTarget', {url: 'about:blank', browserContextId});
  const {sessionId} = await devtools.send('Target.attachToTarget', {targetId, flatten: true});
  const send = (method, params) => devtools.send(method, params, sessionId);
  const pageErrors = [];
  const listener = message => {
    if (message.sessionId !== sessionId || message.method !== 'Runtime.exceptionThrown') return;
    const details = message.params.exceptionDetails;
    pageErrors.push(String(details.exception?.description ?? details.text).split('\n')[0].slice(0, 200));
  };
  devtools.listeners.add(listener);
  const result = {name, url, status: 'FAIL'};
  // Never echo what was typed: redact the account details from anything reported.
  const redact = labels => labels.filter(label => !label.includes(account.password) && !label.includes(account.email));
  const probe = async () => (await send('Runtime.evaluate', {expression: probeSource, returnByValue: true})).result.value;
  const click = async ({x, y}) => {
    for (const type of ['mousePressed', 'mouseReleased']) {
      await send('Input.dispatchMouseEvent', {type, x, y, button: 'left', clickCount: 1});
    }
    await sleep(300);
  };
  const waitFor = async (wanted, timeoutMs) => {
    const deadline = Date.now() + timeoutMs;
    let last = null;
    while (Date.now() < deadline) {
      last = await probe().catch(() => null);
      if (last && wanted.includes(pageState(last))) return {state: pageState(last), probe: last};
      await sleep(500);
    }
    return {state: null, probe: last};
  };
  const started = Date.now();
  try {
    await send('Emulation.setDeviceMetricsOverride', {width: 1440, height: 1000, deviceScaleFactor: 1, mobile: false});
    await send('Runtime.enable');
    await send('Page.enable');
    await send('Page.navigate', {url});

    const form = await waitFor(['sign-in'], loadTimeoutMs);
    if (!form.state) {
      throw Error(`${name} portal did not reach the sign-in screen within ${loadTimeoutMs / 1000} s` +
        (form.probe?.flutter ? ' (the app started but showed no sign-in form)' : ' (the app never rendered)') +
        (pageErrors.length ? `; page error: ${pageErrors[0]}` : ''));
    }
    result.signInScreenMs = Date.now() - started;

    await click(form.probe.user);
    await send('Input.insertText', {text: account.email});
    await click(form.probe.password);
    await send('Input.insertText', {text: account.password});
    for (const type of ['keyDown', 'keyUp']) {
      await send('Input.dispatchKeyEvent', {type, key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13, ...(type === 'keyDown' ? {text: '\r'} : {})});
    }

    const signedIn = await waitFor(['signed-in'], signInTimeoutMs);
    if (!signedIn.state) {
      const shown = redact(signedIn.probe?.labels ?? []).slice(0, 8).join(' | ');
      throw Error(`${name} portal did not sign in within ${signInTimeoutMs / 1000} s` +
        (shown ? `; the page shows: ${shown}` : '') + (pageErrors.length ? `; page error: ${pageErrors[0]}` : ''));
    }
    result.signedInMs = Date.now() - started;
    result.status = 'PASS';
  } catch (error) {
    result.error = error.message;
  } finally {
    result.pageErrors = pageErrors.slice(0, 5);
    devtools.listeners.delete(listener);
    await devtools.send('Target.disposeBrowserContext', {browserContextId}).catch(() => {});
  }
  return result;
}

// sites: [{name, role, url}]. Returns one result per site; sites are checked one at a time.
export async function checkPortalSignIn({sites, accounts, chromePath, loadTimeoutMs = 90000, signInTimeoutMs = 60000}) {
  const plan = sites.map(site => ({...site, account: staffAccount(accounts, site.role)}));
  const chrome = await launchChrome(chromePath ?? await findChrome());
  let devtools;
  try {
    devtools = await DevTools.connect(chrome.url);
    const results = [];
    for (const site of plan) results.push(await signInOnce(devtools, {...site, loadTimeoutMs, signInTimeoutMs}));
    return results;
  } finally {
    devtools?.close();
    await chrome.close();
  }
}

export async function readAccounts(path = defaultAccountsFile) {
  return JSON.parse(await readFile(path, 'utf8'));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const option = name => { const index = process.argv.indexOf(name); return index > 0 ? process.argv[index + 1] : undefined; };
  const sites = [
    {name: 'teacher', role: 'teacher', url: option('--teacher') ?? `${liveSite}/teacher/`},
    {name: 'admin', role: 'admin', url: option('--admin') ?? `${liveSite}/admin/`},
  ];
  const results = await checkPortalSignIn({sites, accounts: await readAccounts(option('--accounts'))});
  const status = results.every(result => result.status === 'PASS') ? 'PASS' : 'FAIL';
  console.log(JSON.stringify({status, results}, null, 2));
  process.exitCode = status === 'PASS' ? 0 : 1;
}
