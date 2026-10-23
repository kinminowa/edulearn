// Run only with the project owner's Application Default Credentials, never inside the app.
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
async function main() {
  const [projectId, uid] = process.argv.slice(2);
  if (!projectId || !uid) throw new Error('Usage: node scripts/bootstrap-admin.js PROJECT_ID AUTH_UID');
  initializeApp({projectId});
  const user=await getAuth().getUser(uid);
  const db=getFirestore(),existing=(await db.doc(`users/${uid}`).get()).data();
  await getAuth().setCustomUserClaims(uid,{...(user.customClaims||{}),role:'admin'});
  const batch=db.batch();
  batch.set(db.doc(`users/${uid}`),{role:existing?.role==='teacher'?'teacher':'admin',admin:true,active:true,updatedAt:FieldValue.serverTimestamp()},{merge:true});
  batch.set(db.doc(`admins/${uid}`),{email:user.email||'',displayName:user.displayName||user.email||'Administrator',addedBy:'bootstrap-admin.js',addedAt:FieldValue.serverTimestamp()},{merge:true});
  await batch.commit();
  console.log('Administrator role provisioned.');
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
