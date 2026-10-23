const fs = require('node:fs');
const path = require('node:path');
const target = path.resolve(__dirname, '../content');
fs.mkdirSync(target, { recursive: true });
for (const name of ['curriculum.json', 'rewards.json', 'grade_quests.json']) {
  fs.copyFileSync(path.resolve(__dirname, '../../../assets/village', name), path.join(target, name));
}
console.log('Backend learning content synchronized with the app.');
