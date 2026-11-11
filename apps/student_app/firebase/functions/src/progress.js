'use strict';
const legacy = require('../content/rewards.json');
const {structured,checkResponse}=require('./question-response');
function createEngine(catalog) {
const curriculum = catalog.markahan;
const venues = curriculum.venues;
const days = venues.flatMap(v => v.days.map(d => ({ ...d, venue: v })));
const interactions = days.flatMap(d => d.interactions.map(i => ({ ...i, dayId: d.id })));
const characters = ['rizal', 'gabriela', 'andres', 'melchora',
  'emilio_jacinto', 'emilio_aguinaldo', 'apolinario_mabini', 'antonio_luna',
  'gregorio_del_pilar', 'manuel_quezon', 'sergio_osmena', 'josefa_llanes_escoda',
  'jose_abad_santos', 'manuel_roxas', 'elpidio_quirino', 'ramon_magsaysay',
  'carlos_garcia', 'diosdado_macapagal'];
const defaultCharacter = 'andres';
function ownedCharacters(state, ...more) {
  return [...new Set([defaultCharacter, ...(state?.ownedCharacters || []), state?.characterId, ...more])]
    .filter(id => characters.includes(id));
}
// Hero unlock rules. Must match HomeCharacter.all in
// apps/student_app/lib/features/home/characters.dart (a test compares the two).
const unlockRules = {
  andres: ['default'], emilio_jacinto: ['level', 5], emilio_aguinaldo: ['quarter', 1],
  apolinario_mabini: ['level', 10], antonio_luna: ['level', 15], gregorio_del_pilar: ['level', 20],
  manuel_quezon: ['quarter', 2], sergio_osmena: ['level', 35], josefa_llanes_escoda: ['level', 40],
  jose_abad_santos: ['level', 45], manuel_roxas: ['quarter', 3], elpidio_quirino: ['level', 65],
  ramon_magsaysay: ['level', 75], carlos_garcia: ['level', 85], diosdado_macapagal: ['quarter', 4],
  rizal: ['level', 3], gabriela: ['level', 12], melchora: ['level', 25],
};
// Same as the app: owned heroes never lock again; others need their progress rule.
function characterUnlocked(state, id) {
  if (ownedCharacters(state).includes(id)) return true;
  const [type, value] = unlockRules[id] || [];
  const done = state?.journey?.completed || [];
  if (type === 'default') return true;
  if (type === 'level') return done.length + 1 >= value;
  if (type === 'quarter') {
    // Same as JourneyProgress.quarterComplete in the app (a quarter with no chapters counts as complete).
    return venues.filter(v => (v.quarter || 1) === value).every(v => v.days.every(d => done.includes(d.id)));
  }
  if (type === 'reward') return (state?.journey?.claims || []).includes(value);
  return false;
}
function requireState(condition, message) { if (!condition) throw new Error(message); }
function initial(name = '') {
  return { name, characterId: null, completed: [], claims: [], villageLevel: 1, explorationClues: [],
    ...(catalog.trackId ? {trackId:catalog.trackId,gradeLevel:catalog.gradeLevel} : {}),
    journey: { version: 2, ...(catalog.courseExpansion?{catalogRevision:catalog.courseExpansion.revision}:{}), currentDayId: days[0].id, claims: [], completed: [], pending: null } };
}
function unlocked(j, day) {
  const vi = venues.findIndex(v => v.id === day.venue.id);
  if(catalog.progressRetention?.completed.includes(day.id)&&j.completed.includes(day.id))return true;
  return venues.slice(0,vi).every(v=>v.days.every(d => j.completed.includes(d.id))) &&
    (day.number === 1 || j.completed.includes(day.venue.days[day.number - 2].id));
}
function ready(j, d) { return d.interactions.length > 0 && d.interactions.every(i => j.claims.includes(i.id)); }
function applyAction(previous, action, payload = {}, now = Date.now()) {
  const state = structuredClone(previous || initial());
  const j = state.journey;
  const current = days.find(d => d.id === j.currentDayId);
  let correct = null;
  switch (action) {
    case 'collectEvidence': {
      requireState(current && !j.pending && unlocked(j,current) && current.adventure?.clues.some(c=>c.id===payload.id),'This lesson clue is locked or unavailable.');
      state.explorationClues=[...new Set([...(state.explorationClues||[]),payload.id])];
      break;
    }
    case 'useHint': {
      const i = interactions.find(i => i.id === payload.id);
      requireState(i && !j.pending && i.dayId === j.currentDayId && unlocked(j, current) && !j.claims.includes(i.id), 'Hint unavailable for this activity.');
      let h = state.hints || { remaining: 3, refillAt: null, eliminated: {} };
      if (h.refillAt !== null && now >= h.refillAt) h = { ...h, remaining: 3, refillAt: null };
      requireState(h.remaining > 0, 'All three hints used. Hints replenish twelve hours after first use.');
      if(structured(i.question)){
        const used=h.revealed?.[i.id]||[];
        const slot=i.question.correctOrder.findIndex((_,n)=>!used.some(r=>r.slot===n));
        requireState(slot>=0,'All available hints for this activity are already shown.');
        const reveal={slot,answerIndex:i.question.correctOrder[slot]};
        state.hints={...h,remaining:h.remaining-1,refillAt:h.refillAt??now+12*60*60*1000,
          revealed:{...h.revealed,[i.id]:[...used,reveal]},lastHint:{id:i.id,...reveal}};
        break;
      }
      const used = h.eliminated?.[i.id] || [];
      const wrong = i.question.answers.findIndex((_, index) => index !== i.question.correctIndex && !used.includes(index));
      requireState(wrong >= 0, 'All available hints for this question are already shown.');
      state.hints = { ...h, remaining: h.remaining - 1, refillAt: h.refillAt ?? now + 12 * 60 * 60 * 1000,
        eliminated: { ...h.eliminated, [i.id]: [...used, wrong] }, lastHint: { id: i.id, eliminatedIndex: wrong } };
      break;
    }
    case 'setName':
      requireState(typeof payload.name === 'string' && payload.name.trim().length > 0 && payload.name.trim().length <= 40, 'Name is required (maximum 40 characters).');
      state.name = payload.name.trim(); break;
    case 'chooseCharacter':
      requireState(characters.includes(payload.id), 'Unknown character.');
      requireState(characterUnlocked(state, payload.id), 'This hero is still locked.');
      // Characters a student has used stay theirs, across levels and grade changes.
      state.ownedCharacters = ownedCharacters(state, payload.id);
      state.characterId = payload.id; break;
    case 'selectDay': {
      const day = days.find(d => d.id === payload.id);
      requireState(day && !j.pending && unlocked(j, day) && day.venue.playable, 'Day is locked or unavailable.');
      j.currentDayId = day.id; break;
    }
    case 'answerLearning': {
      const i = interactions.find(i => i.id === payload.id);
      requireState(i && !j.pending && i.dayId === j.currentDayId && unlocked(j, current), 'Interaction is locked.');
      correct = checkResponse(i.question,payload.choice);
      if (correct && !j.claims.includes(i.id)) j.claims.push(i.id);
      break;
    }
    case 'completeDay': {
      requireState(!j.pending && ready(j, current), 'Complete the discoveries first.');
      if (!j.completed.includes(current.id)) j.completed.push(current.id);
      const next = days[days.indexOf(current) + 1];
      if (next && next.venue.id === current.venue.id && next.venue.playable) j.pending = { from: current.id, to: next.id };
      break;
    }
    case 'arriveDay':
      requireState(j.pending && j.pending.to === payload.id, 'Unexpected arrival.');
      j.currentDayId = payload.id; j.pending = null; break;
    case 'answer': {
      const r = legacy.rewards.find(r => r.id === payload.id);
      requireState(r && r.level === state.villageLevel, 'Reward unavailable.');
      requireState(Number.isInteger(payload.choice) && payload.choice >= 0 && payload.choice < r.question.answers.length, 'Invalid answer.');
      correct = payload.choice === r.question.correctIndex;
      if (correct && !state.claims.includes(r.id)) state.claims.push(r.id);
      break;
    }
    case 'advanceVillage': {
      const level = legacy.levels.find(l => l.id === state.villageLevel);
      requireState(level && legacy.levels.some(l => l.id === state.villageLevel + 1) && legacy.rewards.filter(r => r.level === level.id && state.claims.includes(r.id)).length >= level.required, 'Level unavailable.');
      state.villageLevel++; break;
    }
    default: throw new Error('Unsupported progress action.');
  }
  return { state, correct, summary: summarize(state) };
}
function summarize(state) {
  const grants = {};
  for (const i of [...interactions.filter(i => state.journey.claims.includes(i.id)), ...legacy.rewards.filter(i => state.claims.includes(i.id))]) {
    for (const [key, n] of Object.entries(i.grants)) grants[key] = (grants[key] || 0) + n;
  }
  const quarterNumbers=[...new Set(venues.map(v=>v.quarter||1))];
  const quarterProgress=quarterNumbers.map(quarter=>{
    const chapters=venues.filter(v=>(v.quarter||1)===quarter),all=chapters.flatMap(v=>v.days);
    return {quarter,totalDays:all.length,completedDays:all.filter(d=>state.journey.completed.includes(d.id)).length,
      totalChapters:chapters.length,completedChapters:chapters.filter(v=>v.days.every(d=>state.journey.completed.includes(d.id))).length,
      completed:all.every(d=>state.journey.completed.includes(d.id))};
  });
  return { characterId: state.characterId, ownedCharacters: ownedCharacters(state), currentDayId: state.journey.currentDayId,
    explorationClues:(state.explorationClues||[]).length,
    explorerLessons:days.filter(d=>d.adventure?.clues.length&&d.adventure.clues.every(c=>(state.explorationClues||[]).includes(c.id))).length,
    quarterProgress,yearComplete:quarterProgress.length===4&&quarterProgress.every(q=>q.completed),
    ...(catalog.trackId ? {trackId:catalog.trackId,gradeLevel:catalog.gradeLevel,quarter:days.find(d=>d.id===state.journey.currentDayId)?.quarter || 1} : {}),
    completedDays: state.journey.completed.length, totalDays: days.length,
    discoveries: state.journey.claims.length + state.claims.length,
    xp: grants.xp || 0, coins: grants.coins || 0, collectibles: grants.collectibles || 0,
    completedDayIds: [...state.journey.completed] };
}
return { initial, applyAction, summarize, days, interactions, defaultCharacter, ownedCharacters, characterUnlocked, unlockRules };
}
module.exports = { ...createEngine(require('../content/curriculum.json')), createEngine };
