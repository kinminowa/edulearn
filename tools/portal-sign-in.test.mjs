import test from 'node:test';
import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {checkPortalSignIn, devToolsUrl, findChrome, pageState, staffAccount} from './portal-sign-in.mjs';

const accounts = {staff: [
  {role: 'teacher', email: 'demo.teacher@edulearn.test', password: 'right-password'},
  {role: 'admin', email: 'demo.admin@edulearn.test', password: 'wrong-password'},
]};

test('reads the DevTools address Chrome prints', () => {
  assert.equal(devToolsUrl('noise\nDevTools listening on ws://127.0.0.1:9222/devtools/browser/abc\n'),
    'ws://127.0.0.1:9222/devtools/browser/abc');
  assert.equal(devToolsUrl('starting...'), null);
});

test('only labelled @edulearn.test staff accounts can be used', () => {
  assert.equal(staffAccount(accounts, 'teacher').email, 'demo.teacher@edulearn.test');
  assert.throws(() => staffAccount(accounts, 'student'), /No student test account/);
  assert.throws(() => staffAccount({staff: [{role: 'admin', email: 'principal@school.ph', password: 'x'}]}, 'admin'),
    /not a labelled/);
  assert.throws(() => staffAccount({staff: [{role: 'admin', email: 'a@edulearn.test'}]}, 'admin'), /No admin/);
});

test('page states: blank, sign-in form, signed-in shell', () => {
  assert.equal(pageState(null), 'loading');
  assert.equal(pageState({flutter: false, labels: ['Sign out']}), 'loading');
  assert.equal(pageState({flutter: true, user: {}, password: {}, labels: []}), 'sign-in');
  assert.equal(pageState({flutter: true, user: null, password: null, labels: ['Dashboard', 'Sign out']}), 'signed-in');
  assert.equal(pageState({flutter: true, user: null, password: null, labels: ['Hide navigation']}), 'signed-in');
  // A sign-out label next to a still-visible password field is not a signed-in shell.
  assert.equal(pageState({flutter: true, user: {}, password: {}, labels: ['Sign out']}), 'sign-in');
  assert.equal(pageState({flutter: true, labels: ['Loading']}), 'loading');
});

test('a missing browser is reported clearly', async () => {
  await assert.rejects(findChrome(['/nowhere/chrome']), /CHROME_PATH/);
});

// Stand-in portals: a working sign-in, an app that never renders (like a build missing its
// asset manifests) and a form that rejects the password.
const pages = {
  '/working/': `<flutter-view></flutter-view>
    <form id="f"><input aria-label="Email"><input type="password" aria-label="Password"><button>Sign in</button></form>
    <script>
      f.addEventListener('submit', event => {
        event.preventDefault();
        const ok = f.elements[1].value === 'right-password' && f.elements[0].value === 'demo.teacher@edulearn.test';
        document.body.innerHTML = '<flutter-view></flutter-view>' + (ok
          ? '<span data-sign-in-label>Dashboard</span><span data-sign-in-label>Sign out</span>'
          : '<span data-sign-in-label>Invalid login credentials</span>' + f.outerHTML);
      });
    </script>`,
  '/blank/': `<script>throw new Error('FormatException: Unexpected character (at offset 0)')</script>`,
};

const chrome = await findChrome().catch(() => null);
test('real browser: passes a working portal, fails a blank one and a rejected sign-in',
  {skip: chrome ? false : 'Chrome is not installed', timeout: 120000}, async () => {
    const server = createServer((request, response) => {
      response.writeHead(200, {'content-type': 'text/html'});
      response.end(`<!doctype html><title>Portal</title>${pages[request.url] ?? ''}`);
    });
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    const base = `http://127.0.0.1:${server.address().port}`;
    try {
      const [working, blank, rejected] = await checkPortalSignIn({
        accounts, chromePath: chrome, loadTimeoutMs: 8000, signInTimeoutMs: 5000,
        sites: [
          {name: 'teacher', role: 'teacher', url: `${base}/working/`},
          {name: 'teacher', role: 'teacher', url: `${base}/blank/`},
          {name: 'admin', role: 'admin', url: `${base}/working/`},
        ],
      });
      assert.equal(working.status, 'PASS', working.error);
      assert.ok(working.signInScreenMs <= working.signedInMs);

      assert.equal(blank.status, 'FAIL');
      assert.match(blank.error, /did not reach the sign-in screen.*never rendered.*FormatException/);

      assert.equal(rejected.status, 'FAIL');
      assert.match(rejected.error, /did not sign in.*Invalid login credentials/);
      assert.ok(!rejected.error.includes('wrong-password'), 'the password is never reported');
    } finally {
      server.close();
    }
  });
