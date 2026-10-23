// Trusted project-owner tool, never shipped to a browser or student app.
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
async function main() {
  const [projectId, uid] = process.argv.slice(2);
  if (!projectId || !uid) throw new Error('Usage: node scripts/approve-teacher.js PROJECT_ID EXISTING_AUTH_UID');
  initializeApp({projectId});
  const user = await getAuth().getUser(uid);
  if (user.disabled || !user.emailVerified || !user.email) throw new Error('Use an existing enabled teacher account with a verified email.');
  const db = getFirestore();
  await db.runTransaction(async tx => {
    const old = (await tx.get(db.doc(`users/${uid}`))).data();
    if (old && old.role !== 'teacher') throw new Error('Account already has another role.');
    tx.set(db.doc(`users/${uid}`), {role:'teacher',active:true,email:user.email,updatedAt:FieldValue.serverTimestamp()}, {merge:true});
    tx.set(db.doc(`teachers/${uid}`), {displayName:user.displayName || 'Teacher',email:user.email,role:'teacher',status:'active',updatedAt:FieldValue.serverTimestamp()}, {merge:true});
  });
  console.log('Existing teacher approved; no admin dashboard required.');
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
