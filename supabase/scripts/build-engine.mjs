import {build} from 'esbuild';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
await build({stdin:{contents:`
  export { createEngine } from './apps/student_app/firebase/functions/src/progress.js';
  export { catalogForGrade, publicCatalog, migrateState, refreshSceneLayout } from './apps/student_app/firebase/functions/src/grade-quests.js';
`,resolveDir:root,sourcefile:'engine-entry.js'},
  outfile:fileURLToPath(new URL('../functions/_shared/engine.mjs',import.meta.url)),
  bundle:true,format:'esm',platform:'neutral',target:'es2022',logLevel:'warning'});
