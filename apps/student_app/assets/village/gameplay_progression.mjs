// Existing saved progress determines whether Next walks, loads, or returns to map.
export function nextGameAction(state) {
  if (!state.completed.includes(state.currentDayId)) return null;
  if (state.pending) return {type:'walk',label:`Next · Level ${state.levelNumber + 1}`};
  if (state.nextLevel) return {type:'nextLevel',label:`Next · Level ${state.levelNumber + 1}`};
  return {type:'map',label:state.yearComplete?'AP Explorer · Journey map':'Markahan complete · Journey map'};
}
