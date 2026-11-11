// ST-20 (desktop part): the live landing page and portals in Mozilla Firefox (Gecko), using
// Playwright's Firefox build. Only public pages are opened; text is typed into the sign-in
// fields to check they work, but the form is never submitted.
// Usage: PLAYWRIGHT_BROWSERS_PATH=<browsers dir> node tools/chapter4/firefox-check.mjs <folder with node_modules/playwright> <evidence folder>
import { createRequire } from 'node:module';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const [pwDir, outDir = '.'] = process.argv.slice(2);
mkdirSync(outDir, { recursive: true });
const { firefox } = createRequire(join(pwDir, 'package.json'))('playwright');
const SITE = 'https://edulearn-students-6f82.web.app';
const PAGES = [['Landing page', '/'], ['Teacher portal', '/teacher/'], ['Admin portal', '/admin/']];
const SIZES = [['Desktop', 1366, 768, false], ['Phone', 390, 844, true]];
const browser = await firefox.launch();
const version = browser.version();
const results = [];
for (const [name, path] of PAGES) for (const [size, width, height, isMobile] of SIZES) {
  const context = await browser.newContext({ viewport: { width, height }, hasTouch: isMobile }); // Firefox has no mobile emulation; phone = small touch screen
  const page = await context.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(String(e).slice(0, 160)));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text().slice(0, 160)); });
  await page.addInitScript(() => { window.__firstFrame = null; window.addEventListener('flutter-first-frame', () => { window.__firstFrame = performance.now(); }); });
  await page.goto(SITE + path, { waitUntil: 'load', timeout: 60000 });
  let typed = null;
  if (path !== '/') {
    await page.waitForFunction(() => window.__firstFrame !== null, null, { timeout: 30000 }).catch(() => {});
    await page.waitForFunction(() => document.querySelectorAll('input').length >= 2, null, { timeout: 15000 }).catch(() => {});
    const email = page.locator('input:not([type="password"])').first();
    if (await email.count()) { await email.click(); await page.keyboard.type('firefox.check@example.test'); typed = await email.inputValue(); }
  }
  const state = await page.evaluate(() => ({ load: Math.round(performance.getEntriesByType('navigation')[0].loadEventEnd),
    firstFrame: window.__firstFrame && Math.round(window.__firstFrame), overflowX: document.documentElement.scrollWidth > innerWidth + 1,
    flutter: !!document.querySelector('flutter-view, flt-glass-pane') }));
  const shot = `ST-20-firefox-${path.replace(/\//g, '') || 'landing'}-${size.toLowerCase()}.png`;
  await page.screenshot({ path: join(outDir, shot) });
  const isApp = path !== '/';
  const r = { browser: `Firefox ${version}`, page: name, size, readyMs: isApp ? state.firstFrame : state.load, loadMs: state.load,
    rendered: isApp ? state.flutter && state.firstFrame !== null : true, horizontalScroll: state.overflowX,
    signInFieldAcceptsTyping: isApp ? typed === 'firefox.check@example.test' : null, consoleErrors: errors, screenshot: shot };
  // ST-20 requirement: pages display and work. Load time is recorded separately (observation),
  // because Flutter serves Firefox its JavaScript + CanvasKit build and headless Firefox renders in software.
  r.pass = r.rendered && !r.horizontalScroll && errors.length === 0 && (r.signInFieldAcceptsTyping ?? true);
  r.within3s = (r.readyMs ?? 99999) <= 3000;
  results.push(r);
  console.log(`${r.pass ? 'PASS' : 'FAIL'} ${r.browser} ${name.padEnd(15)} ${size.padEnd(8)} ready_ms=${r.readyMs} within_3s=${r.within3s} hscroll=${r.horizontalScroll} typing=${r.signInFieldAcceptsTyping} console_errors=${errors.length}${errors.length ? ' ' + JSON.stringify(errors) : ''}`);
  await context.close();
}
await browser.close();
writeFileSync(join(outDir, 'ST-20-firefox.json'), JSON.stringify({ checkedAt: new Date().toISOString(), engine: 'Playwright Firefox (Gecko) ' + version, results }, null, 2));
console.log(`ST-20 Firefox: ${results.filter(r => r.pass).length}/${results.length} passed`);
