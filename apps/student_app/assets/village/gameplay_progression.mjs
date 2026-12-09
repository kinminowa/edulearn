// Existing saved progress determines whether Next walks, loads, or returns to map.
export function nextGameAction(state) {
  if (!state.completed.includes(state.currentDayId)) return null;
  if (state.pending) return {type:'walk',label:`Next · Level ${state.levelNumber + 1}`};
  if (state.nextLevel) return {type:'nextLevel',label:`Next · Level ${state.levelNumber + 1}`};
  return {type:'map',label:state.yearComplete?'AP Explorer · Journey map':'Markahan complete · Journey map'};
}

// Picks what the action button offers. Once every discovery is answered, the
// finish point is the goal: answered characters stop competing for the
// button, so the student is not sent back to a question they already solved.
export function pickTarget({state, day, items, at, distance, finishRadius = 2.4}) {
 const ready = state.readyToComplete && !state.completed?.includes(day.id) && !state.venueComplete;
 if (ready && distance(at, day.destination) <= finishRadius) {
  return {id: day.id, destination: true, label: `Finish Day ${day.number}`};
 }
 return items
  .filter(i => (!state.claims.includes(i.id) || (i.kind === 'npc' && !ready)) && distance(at, i.position) <= i.radius)
  .sort((a, b) => distance(at, a.position) - distance(at, b.position))[0];
}

// One-line HUD guidance once the level can be finished.
export function finishGuidance(state, day) {
 if (!state.readyToComplete || state.completed?.includes(day.id) || state.venueComplete) return null;
 return `All discoveries found · Walk to the Day ${day.number} marker to finish`;
}

// The one destination the on-screen pointer should indicate. Saved claims,
// rather than nearby scenery, decide what comes next.
export function nextDestination(state, day) {
 if (!day || state.pending || state.completed?.includes(day.id)) return null;
 const interaction=day.interactions.find(i=>!state.claims.includes(i.id));
 if(interaction)return {id:interaction.id,label:interaction.label,position:interaction.position};
 if(state.readyToComplete)return {id:day.id,label:`Finish Day ${day.number}`,position:day.destination};
 return null;
}

// CSS arrows start upright. Camera yaw rotates the view around the player;
// adding it to the world bearing keeps the pointer aligned with the screen.
export function destinationAngle(from,to,cameraYaw) {
 const bearing=Math.atan2(to.x-from.x,from.z-to.z);
 return Math.atan2(Math.sin(bearing+cameraYaw),Math.cos(bearing+cameraYaw));
}
