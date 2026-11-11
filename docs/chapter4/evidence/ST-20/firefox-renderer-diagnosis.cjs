const { firefox, chromium } = require('playwright');
(async () => {
  const b = await firefox.launch(); const c = await b.newContext({ viewport: { width: 1366, height: 768 } }); const p = await c.newPage();
  await p.addInitScript(() => { window.__ff = null; addEventListener('flutter-first-frame', () => { window.__ff = performance.now(); }); });
  for (const visit of ['first', 'repeat']) {
    await p.goto('https://edulearn-students-6f82.web.app/teacher/', { waitUntil: 'load' });
    await p.waitForFunction(() => window.__ff !== null, null, { timeout: 30000 });
    const r = await p.evaluate(() => ({ ff: Math.round(window.__ff), files: performance.getEntriesByType('resource').filter(e => /main\.dart|canvaskit|skwasm/.test(e.name)).map(e => `${e.name.split('/').slice(-2).join('/')} ${Math.round(e.duration)}ms ${Math.round(e.transferSize/1024)}KB`) }));
    console.log(visit, 'first_frame_ms=' + r.ff); console.log('  ' + r.files.join('\n  '));
  }
  console.log('wasm GC support:', await p.evaluate(() => { try { return WebAssembly.validate(new Uint8Array([0,97,115,109,1,0,0,0,1,5,1,95,1,127,0])); } catch { return 'error'; } }));
  await b.close();
})();
