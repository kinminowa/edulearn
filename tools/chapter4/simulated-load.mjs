// ST-23 Performance (simulation): 30 simulated students of one class use the game at the same moment.
// Synthetic data only. Runs the complete server side locally (all migrations, the real student-api
// Edge Function and the game engine). It is a simulation in the test environment, not 30 real phones
// on the live server.
// Usage (from supabase/): node ../tools/chapter4/simulated-load.mjs <evidence folder>
import { writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { createDatabase, studentApi } from '../../supabase/tests/chapter4/harness.mjs';
import { catalogForGrade, createEngine } from '../../supabase/functions/_shared/engine.mjs';

const outDir = process.argv[2] ?? '.';
mkdirSync(outDir, { recursive: true });
const STUDENTS = 30, TARGET_MS = 3000;
const h = await createDatabase([['Admin', 'admin'], ['Teacher', 'teacher']]);
const cls = await h.createClass('Teacher', 5, 'Simulation');
const names = [];
for (let i = 1; i <= STUDENTS; i++) {
  const name = `Sim${String(i).padStart(2, '0')}`;
  await h.enrollStudent(name, cls.classId, `SIM-${String(i).padStart(3, '0')}`);
  names.push(name);
}
const api = await studentApi(h);
const engine = createEngine(catalogForGrade(5));
const mission = engine.days[0].interactions[0];
const timings = [];
const timed = async (label, fn) => {
  const t = performance.now(); const r = await fn();
  timings.push({ label, ms: performance.now() - t, status: r.status });
  return r;
};
// Each simulated student does what a learner does in class, all 30 at the same moment.
const started = performance.now();
await Promise.all(names.map(async name => {
  const track = await timed('open quest track', () => api(name, { action: 'getStudentQuestTrack' }));
  const trackId = track.body.state.trackId;
  await timed('choose hero', () => api(name, { action: 'studentAction', data: { actionId: `${name}-hero`, action: 'chooseCharacter', payload: { id: 'andres', _trackId: trackId } } }));
  await timed('answer mission', () => api(name, { action: 'studentAction', data: { actionId: `${name}-answer`, action: 'answerLearning', payload: { id: mission.id, choice: mission.question.correctIndex, _trackId: trackId } } }));
  await timed('finish day', () => api(name, { action: 'studentAction', data: { actionId: `${name}-day`, action: 'completeDay', payload: { _trackId: trackId } } }));
}));
const wall = performance.now() - started;
const saved = (await h.query("select count(*)::int n from public.student_progress p join public.roster r on r.id=p.student_id where r.student_number like 'SIM-%' and (p.summary->>'completedDays')::int=1 and (p.summary->>'xp')::int=20"))[0].n;
const ms = timings.map(t => t.ms).sort((a, b) => a - b);
const avg = ms.reduce((a, b) => a + b, 0) / ms.length;
const failed = timings.filter(t => t.status !== 200).length;
const result = { checkedAt: new Date().toISOString(), environment: 'local test environment (PGlite PostgreSQL 17.5 + real student-api + game engine) on the test laptop; synthetic data',
  students: STUDENTS, requests: timings.length, averageMs: Math.round(avg), medianMs: Math.round(ms[Math.floor(ms.length / 2)]),
  slowestMs: Math.round(ms.at(-1)), failedRequests: failed, studentsWithDay1Saved: saved, wallClockMs: Math.round(wall),
  pass: avg <= TARGET_MS && failed === 0 && saved === STUDENTS };
writeFileSync(join(outDir, 'ST-23-simulated-load.json'), JSON.stringify({ ...result, timings }, null, 2));
console.log(JSON.stringify(result, null, 1));
await h.close();
