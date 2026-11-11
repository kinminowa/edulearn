// ST-24 Reliability: long run with regular transactions (default 8 hours).
// Part A (every minute): regular classroom transactions on the complete local server side
//   (all migrations, real student-api Edge Function and game engine) with a data check after each cycle.
// Part B (every 5 minutes): read-only availability probe of the live site.
// Usage (from supabase/): node ../tools/chapter4/soak.mjs <hours> <evidence folder>
import { appendFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { createDatabase, studentApi, tf } from '../../supabase/tests/chapter4/harness.mjs';

const hours = Number(process.argv[2] ?? 8), outDir = process.argv[3] ?? '.';
mkdirSync(outDir, { recursive: true });
const log = join(outDir, 'ST-24-soak-log.jsonl');
const SITE = 'https://edulearn-students-6f82.web.app', FN = 'https://lxehcxtccgjlhzovsuzz.supabase.co/functions/v1/student-api';
const started = Date.now(), end = started + hours * 3600e3;
const write = o => appendFileSync(log, JSON.stringify({ at: new Date().toISOString(), ...o }) + '\n');

const h = await createDatabase([['Admin', 'admin'], ['Teacher', 'teacher']]);
const cls = await h.createClass('Teacher', 5, 'Soak');
await h.enrollStudent('Ana', cls.classId, 'SOAK-001');
await h.enrollStudent('Ben', cls.classId, 'SOAK-002');
const api = await studentApi(h);
const trackId = (await api('Ana', { action: 'getStudentQuestTrack' })).body.state.trackId;
await api('Ben', { action: 'getStudentQuestTrack' });
const ana = (await h.query("select id from public.roster where student_number='SOAK-001'"))[0].id;
const ben = (await h.query("select id from public.roster where student_number='SOAK-002'"))[0].id;
const { workId } = await h.publishQuiz('Teacher', cls.classId, 'Soak quiz', [tf('Q1', 0, 1)], { attempts: 20 });

let cycles = 0, cycleErrors = 0, dataMismatches = 0, probes = 0, probeFailures = 0, lastProbe = 0;
const maxMs = [];
write({ event: 'start', hours, node: process.version });
while (Date.now() < end) {
  const t0 = performance.now();
  try {
    cycles++;
    const r = await api('Ana', { action: 'studentAction', data: { actionId: `soak-${cycles}`, action: 'setName', payload: { name: `Ana ${cycles}`, _trackId: trackId } } });
    if (r.status !== 200) throw new Error(`game action HTTP ${r.status}`);
    await h.as('Teacher', () => h.rpc('publish_announcement', [cls.classId, `Paalala ${cycles}`, 'Soak test']));
    const day = (await h.query('select private.school_today()::text d'))[0].d;
    await h.as('Teacher', () => h.rpc('save_attendance', [cls.classId, day, [{ studentId: ana, status: cycles % 2 ? 'present' : 'late' }, { studentId: ben, status: 'present' }]]));
    await h.as('Ben', () => h.rpc('post_class_comment', [null, `Comment ${cycles}`, null]));
    if (cycles % 10 === 0) { // a quiz retake every 10 cycles
      await h.as('Ben', () => h.rpc('begin_student_activity', [workId, cycles > 10]));
      await h.as('Ben', () => h.rpc('submit_student_activity', [workId, [0], '']));
    }
    const room = await h.as('Ana', () => h.rpc('get_student_classroom', []));
    // Data check: everything sent so far is stored exactly once, with the latest values.
    const [c] = await h.query(`select (select count(*)::int from public.announcements where class_id=$1) a,
      (select count(*)::int from public.class_comments where class_id=$1) m,
      (select state->>'name' from public.student_progress where student_id=$2) n,
      (select count(*)::int from public.attendance where class_id=$1) at`, [cls.classId, ana]);
    const ok = c.a === cycles && c.m === cycles && c.n === `Ana ${cycles}` && room.announcements.length === cycles && c.at >= 2;
    if (!ok) { dataMismatches++; write({ event: 'mismatch', cycles, counts: c }); }
  } catch (e) { cycleErrors++; write({ event: 'error', cycles, message: String(e.message ?? e).slice(0, 200) }); }
  maxMs.push(performance.now() - t0);
  if (Date.now() - lastProbe >= 5 * 60e3) {
    lastProbe = Date.now(); probes++;
    try {
      const codes = await Promise.all(['/', '/teacher/', '/admin/'].map(async p => (await fetch(SITE + p, { cache: 'no-store', signal: AbortSignal.timeout(30000) })).status));
      const version = (await (await fetch(`${SITE}/release.json`, { cache: 'no-store', signal: AbortSignal.timeout(30000) })).json()).version;
      const fn = (await fetch(FN, { method: 'POST', body: '{}', headers: { 'content-type': 'application/json' }, signal: AbortSignal.timeout(30000) })).status;
      const pass = codes.every(x => x === 200) && fn === 401;
      if (!pass) probeFailures++;
      write({ event: 'probe', probes, codes, version, studentApiWithoutSignIn: fn, pass });
    } catch (e) { probeFailures++; write({ event: 'probe', probes, pass: false, error: String(e.message ?? e).slice(0, 200) }); }
  }
  if (cycles % 30 === 0) write({ event: 'progress', cycles, cycleErrors, dataMismatches, probes, probeFailures,
    heapMB: Math.round(process.memoryUsage().heapUsed / 1048576), slowestCycleMs: Math.round(Math.max(...maxMs.slice(-30))) });
  await new Promise(r => setTimeout(r, Math.max(0, 60e3 - (performance.now() - t0))));
}
const summary = { event: 'end', hours: +((Date.now() - started) / 3600e3).toFixed(2), cycles, transactions: cycles * 5 + Math.floor(cycles / 10) * 2,
  cycleErrors, dataMismatches, probes, probeFailures, slowestCycleMs: Math.round(Math.max(...maxMs)),
  heapMB: Math.round(process.memoryUsage().heapUsed / 1048576), pass: cycleErrors === 0 && dataMismatches === 0 && probeFailures === 0 };
write(summary);
writeFileSync(join(outDir, 'ST-24-summary.json'), JSON.stringify(summary, null, 2));
console.log(JSON.stringify(summary));
await h.close();
