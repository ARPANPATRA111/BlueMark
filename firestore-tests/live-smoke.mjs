// Live smoke test of the *deployed* rules, using disposable accounts in a
// throw-away institution (QA<timestamp>). Re-runs the key 14a–14c attacks
// against the real project, then deletes the test accounts it created.
//
//   FIREBASE_API_KEY=... FIREBASE_PROJECT_ID=... node live-smoke.mjs
//
// Firestore documents under tenants/QA* and the test users' profiles are
// left for cleanup with:  firebase firestore:delete -r tenants/<QA id>
import { initializeApp, deleteApp } from 'firebase/app';
import { createUserWithEmailAndPassword, deleteUser, getAuth } from 'firebase/auth';
import {
  collection, doc, getDoc, getDocs, getFirestore, query, serverTimestamp,
  setDoc, terminate, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const apiKey = process.env.FIREBASE_API_KEY;
const projectId = process.env.FIREBASE_PROJECT_ID;
if (!apiKey || !projectId) {
  console.error('Set FIREBASE_API_KEY and FIREBASE_PROJECT_ID');
  process.exit(2);
}

const T = `QA${Date.now().toString(36).toUpperCase()}`;
const sessions = [];
let failures = 0;

async function signUp(name) {
  const app = initializeApp({ apiKey, projectId }, name);
  const auth = getAuth(app);
  const cred = await createUserWithEmailAndPassword(auth, `${name}.${T.toLowerCase()}@bluemark-qa.invalid`, `Qa-${T}-pass!`);
  const s = { app, auth, db: getFirestore(app), uid: cred.user.uid, user: cred.user };
  sessions.push(s);
  return s;
}

const profile = (s, data) => ({
  uid: s.uid, isActive: true, displayName: data.role, email: s.user.email,
  createdAt: serverTimestamp(), updatedAt: serverTimestamp(), ...data,
});

async function expectOk(label, fn) {
  try { await fn(); console.log(`  ✔ ${label}`); }
  catch (e) { failures++; console.log(`  ✖ ${label} — expected success, got ${e.code ?? e.message}`); }
}
async function expectDenied(label, fn) {
  try { await fn(); failures++; console.log(`  ✖ ${label} — expected PERMISSION_DENIED, but it succeeded`); }
  catch (e) {
    if (e.code === 'permission-denied') console.log(`  ✔ ${label} (denied)`);
    else { failures++; console.log(`  ✖ ${label} — unexpected ${e.code ?? e.message}`); }
  }
}

try {
  console.log(`Institution under test: ${T}`);
  const admin = await signUp('admin');
  const teacher = await signUp('teacher');
  const alice = await signUp('alice');
  const mallory = await signUp('mallory');

  console.log('Sign-up');
  await expectOk('admin creates a new institution', async () => {
    const b = writeBatch(admin.db);
    b.set(doc(admin.db, `tenants/${T}`), { ownerUid: admin.uid, createdAt: serverTimestamp() });
    b.set(doc(admin.db, `users/${admin.uid}`), profile(admin, { tenantId: T, role: 'admin' }));
    await b.commit();
  });
  await expectDenied('teacher signs up as an approved teacher', () =>
    setDoc(doc(teacher.db, `users/${teacher.uid}`), profile(teacher, { tenantId: T, role: 'teacher' })));
  await expectOk('teacher signs up as pending', () =>
    setDoc(doc(teacher.db, `users/${teacher.uid}`), profile(teacher, { tenantId: T, role: 'pendingTeacher' })));
  await expectOk('alice signs up as student A1', () =>
    setDoc(doc(alice.db, `users/${alice.uid}`), profile(alice, { tenantId: T, role: 'student', rollNumber: 'A1' })));
  await expectOk('alice links roster entry A1', () =>
    setDoc(doc(alice.db, `tenants/${T}/students/A1`), { rollNumber: 'A1', name: 'Alice', linkedUserId: alice.uid, tenantId: T, updatedAt: serverTimestamp() }, { merge: true }));
  await expectOk("mallory signs up typing Alice's roll", () =>
    setDoc(doc(mallory.db, `users/${mallory.uid}`), profile(mallory, { tenantId: T, role: 'student', rollNumber: 'A1' })));

  console.log('14a – role escalation');
  await expectDenied('pending teacher self-approves', () => updateDoc(doc(teacher.db, `users/${teacher.uid}`), { role: 'teacher' }));
  await expectDenied('student self-promotes to admin', () => updateDoc(doc(alice.db, `users/${alice.uid}`), { role: 'admin' }));
  await expectDenied('student switches institution', () => updateDoc(doc(alice.db, `users/${alice.uid}`), { tenantId: 'OTHER' }));
  await expectOk('admin approves the teacher', () => updateDoc(doc(admin.db, `users/${teacher.uid}`), { role: 'teacher', teacherApproved: true }));

  console.log('Keys');
  await expectOk('teacher creates the institution key', () => setDoc(doc(teacher.db, `tenants/${T}/secure/ble`), { key: 'qa', version: 1 }));
  await expectOk('teacher provisions A1', () => setDoc(doc(teacher.db, `tenants/${T}/ble_keys/A1`), { key: 'qa-a1', version: 1 }));
  await expectDenied('student reads the institution key', () => getDoc(doc(alice.db, `tenants/${T}/secure/ble`)));
  await expectOk('alice reads her own key', () => getDoc(doc(alice.db, `tenants/${T}/ble_keys/A1`)));

  console.log('14b – roll takeover');
  await expectDenied("mallory links Alice's roster entry", () =>
    setDoc(doc(mallory.db, `tenants/${T}/students/A1`), { rollNumber: 'A1', name: 'M', linkedUserId: mallory.uid, tenantId: T, updatedAt: serverTimestamp() }, { merge: true }));
  await expectDenied("mallory reads Alice's key", () => getDoc(doc(mallory.db, `tenants/${T}/ble_keys/A1`)));
  await expectDenied('alice marks herself present', () => updateDoc(doc(alice.db, `tenants/${T}/students/A1`), { lastAttendanceStatus: 'present' }));

  console.log('Attendance & 14c');
  await expectOk('teacher saves attendance + receipt', async () => {
    const b = writeBatch(teacher.db);
    b.set(doc(teacher.db, `tenants/${T}/attendance/r1`), { id: 'r1', tenantId: T, sessionId: 's1', classId: 'c', teacherId: teacher.uid, createdAt: new Date().toISOString(), students: [{ rollNumber: 'A1' }] });
    b.set(doc(teacher.db, `tenants/${T}/attendance_receipts/r1_A1`), { rollNumber: 'A1', teacherId: teacher.uid, status: 'present', markedAt: new Date().toISOString() });
    await b.commit();
  });
  await expectOk('alice reads her receipts', () => getDocs(query(collection(alice.db, `tenants/${T}/attendance_receipts`), where('rollNumber', '==', 'A1'))));
  await expectDenied("mallory reads Alice's receipts", () => getDocs(query(collection(mallory.db, `tenants/${T}/attendance_receipts`), where('rollNumber', '==', 'A1'))));
  await expectDenied('alice changes her roll number', () => updateDoc(doc(alice.db, `users/${alice.uid}`), { rollNumber: 'B2' }));
} finally {
  for (const s of sessions) {
    try { await deleteUser(s.user); } catch (e) { console.log(`  (could not delete auth user ${s.uid}: ${e.code})`); }
    try { await terminate(s.db); await deleteApp(s.app); } catch {}
  }
  console.log(`Test institution: ${T}  user ids: ${sessions.map((s) => s.uid).join(',')}`);
  console.log(failures === 0 ? 'LIVE SMOKE: ALL PASSED' : `LIVE SMOKE: ${failures} FAILURE(S)`);
  process.exitCode = failures === 0 ? 0 : 1;
}
