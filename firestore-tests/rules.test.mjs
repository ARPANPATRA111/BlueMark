// Security-rules tests for ../firestore.rules, run in the Firestore emulator:
//   cd firestore-tests && npm install && npm run emulator:test
//
// Each block maps to a finding from the security review (14a–14c) or a
// protection the app relies on. Writes use the same shapes the app sends.
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const T = 'ACME';
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-bluemark',
    firestore: {
      rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 8085,
    },
  });
});

after(async () => {
  await env.cleanup();
});

const now = () => Timestamp.now();
const longAgo = () => Timestamp.fromMillis(Date.now() - 60 * 60 * 1000);

/** Seeds: institution ACME (admin, teacher, students alice & bob) and OTHER. */
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const user = (uid, data) => setDoc(doc(db, 'users', uid), { uid, isActive: true, createdAt: longAgo(), ...data });
    await setDoc(doc(db, 'tenants', T), { ownerUid: 'admin' });
    await setDoc(doc(db, 'tenants', 'OTHER'), { ownerUid: 'otherAdmin' });
    await user('admin', { tenantId: T, role: 'admin', displayName: 'Ada', email: 'a@x.io' });
    await user('otherAdmin', { tenantId: 'OTHER', role: 'admin', displayName: 'Olga', email: 'o@x.io' });
    await user('teacher', { tenantId: T, role: 'teacher', displayName: 'Tom', email: 't@x.io' });
    await user('pending', { tenantId: T, role: 'pendingTeacher', displayName: 'Pat', email: 'p@x.io' });
    await user('retired', { tenantId: T, role: 'teacher', displayName: 'Rex', email: 'r@x.io', isActive: false });
    await user('alice', { tenantId: T, role: 'student', rollNumber: 'A001', displayName: 'Alice', email: 'al@x.io' });
    await user('bob', { tenantId: T, role: 'student', rollNumber: 'B002', displayName: 'Bob', email: 'b@x.io' });
    await setDoc(doc(db, `tenants/${T}/students/A001`), {
      rollNumber: 'A001', name: 'Alice', linkedUserId: 'alice', tenantId: T,
      lastAttendanceStatus: 'present', lastAttendanceRecordId: 'r1',
    });
    await setDoc(doc(db, `tenants/${T}/students/B002`), { rollNumber: 'B002', name: 'Bob', linkedUserId: 'bob', tenantId: T });
    // Pre-added by an admin, nobody has signed up for it yet.
    await setDoc(doc(db, `tenants/${T}/students/C003`), { rollNumber: 'C003', name: 'Cara', tenantId: T });
    await setDoc(doc(db, `tenants/${T}/secure/ble`), { key: 'tenant-secret', version: 1 });
    await setDoc(doc(db, `tenants/${T}/ble_keys/A001`), { key: 'alice-key', version: 1 });
    await setDoc(doc(db, `tenants/${T}/ble_keys/C003`), { key: 'cara-key', version: 1 });
    await setDoc(doc(db, `tenants/${T}/attendance_receipts/r1_A001`), { rollNumber: 'A001', teacherId: 'teacher', status: 'present' });
    await setDoc(doc(db, `tenants/${T}/attendance_receipts/r1_B002`), { rollNumber: 'B002', teacherId: 'teacher', status: 'present' });
    await setDoc(doc(db, `tenants/${T}/active_sessions/s1`), { id: 's1', teacherId: 'teacher', isActive: true, requiresCode: true });
    await setDoc(doc(db, `tenants/${T}/active_sessions/s1/seen/A001`), { seenAt: now(), teacherId: 'teacher' });
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();

const newUser = (uid, data) => ({
  uid, isActive: true, displayName: 'New', email: `${uid}@x.io`, createdAt: serverTimestamp(), ...data,
});

// ─────────────────────────── 14a: roles & tenants ───────────────────────────
describe('14a – nobody can grant themselves a role or switch institution', () => {
  test('student cannot promote themselves to admin', async () => {
    await assertFails(updateDoc(doc(as('alice'), 'users/alice'), { role: 'admin' }));
  });

  test('student cannot move to another institution', async () => {
    await assertFails(updateDoc(doc(as('alice'), 'users/alice'), { tenantId: 'OTHER' }));
  });

  test('pending teacher cannot approve themselves', async () => {
    await assertFails(updateDoc(doc(as('pending'), 'users/pending'), { role: 'teacher', teacherApproved: true }));
  });

  test('users may still edit their display name', async () => {
    await assertSucceeds(updateDoc(doc(as('alice'), 'users/alice'), { displayName: 'Alice B', updatedAt: serverTimestamp() }));
  });

  test('sign-up cannot create an admin of an existing institution', async () => {
    await assertFails(setDoc(doc(as('eve'), 'users/eve'), newUser('eve', { tenantId: T, role: 'admin' })));
  });

  test('sign-up cannot create an approved teacher', async () => {
    await assertFails(setDoc(doc(as('eve'), 'users/eve'), newUser('eve', { tenantId: T, role: 'teacher' })));
  });

  test('sign-up as pending teacher in an existing institution works', async () => {
    await assertSucceeds(setDoc(doc(as('eve'), 'users/eve'), newUser('eve', { tenantId: T, role: 'pendingTeacher' })));
  });

  test('sign-up as student works, but only for an existing institution', async () => {
    await assertSucceeds(setDoc(doc(as('eve'), 'users/eve'), newUser('eve', { tenantId: T, role: 'student', rollNumber: 'E005' })));
    await assertFails(setDoc(doc(as('zed'), 'users/zed'), newUser('zed', { tenantId: 'NOPE', role: 'student', rollNumber: 'Z1' })));
  });

  test('student sign-up requires a valid roll number', async () => {
    await assertFails(setDoc(doc(as('eve'), 'users/eve'), newUser('eve', { tenantId: T, role: 'student', rollNumber: 'bad roll' })));
  });

  test('sign-up cannot create a profile for someone else', async () => {
    await assertFails(setDoc(doc(as('eve'), 'users/victim'), newUser('victim', { tenantId: T, role: 'student', rollNumber: 'V1' })));
  });

  test('a new admin can create a brand-new institution (app batch)', async () => {
    const db = as('founder');
    const batch = writeBatch(db);
    batch.set(doc(db, 'tenants/NEWCO'), { ownerUid: 'founder', createdAt: serverTimestamp() });
    batch.set(doc(db, 'users/founder'), newUser('founder', { tenantId: 'NEWCO', role: 'admin' }));
    await assertSucceeds(batch.commit());
  });

  test('cannot take over an existing institution by re-creating it', async () => {
    const db = as('founder');
    const batch = writeBatch(db);
    batch.set(doc(db, `tenants/${T}`), { ownerUid: 'founder' });
    batch.set(doc(db, 'users/founder'), newUser('founder', { tenantId: T, role: 'admin' }));
    await assertFails(batch.commit());
  });

  test('cannot create an institution document without becoming its admin', async () => {
    await assertFails(setDoc(doc(as('eve'), 'tenants/SOLO'), { ownerUid: 'eve' }));
  });

  test('admin can approve a pending teacher in their institution', async () => {
    await assertSucceeds(updateDoc(doc(as('admin'), 'users/pending'), { role: 'teacher', teacherApproved: true }));
  });

  test("admin cannot touch another institution's users", async () => {
    await assertFails(updateDoc(doc(as('otherAdmin'), 'users/pending'), { role: 'teacher' }));
    await assertFails(getDoc(doc(as('otherAdmin'), 'users/alice')));
  });

  test('admin cannot move a user to another institution', async () => {
    await assertFails(updateDoc(doc(as('admin'), 'users/alice'), { tenantId: 'OTHER' }));
  });

  test('teachers cannot change roles', async () => {
    await assertFails(updateDoc(doc(as('teacher'), 'users/alice'), { role: 'teacher' }));
  });

  test('admin user list query works; students cannot list users', async () => {
    await assertSucceeds(getDocs(query(collection(as('admin'), 'users'), where('tenantId', '==', T))));
    await assertFails(getDocs(query(collection(as('alice'), 'users'), where('tenantId', '==', T))));
  });
});

// ─────────────────────────── 14b: roster takeover ───────────────────────────
describe("14b – a student cannot take over another student's roll number", () => {
  test("cannot claim a roll linked to someone else (even claiming it at sign-up)", async () => {
    // Mallory signs up typing Alice's roll number.
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/mallory'), { uid: 'mallory', tenantId: T, role: 'student', rollNumber: 'A001', isActive: true, createdAt: now() }));
    const db = as('mallory');
    await assertFails(setDoc(doc(db, `tenants/${T}/students/A001`), {
      rollNumber: 'A001', name: 'Mallory', linkedUserId: 'mallory', tenantId: T, updatedAt: serverTimestamp(),
    }, { merge: true }));
  });

  test("a false claim gives no access to the victim's key, record or receipts", async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/mallory'), { uid: 'mallory', tenantId: T, role: 'student', rollNumber: 'A001', isActive: true, createdAt: now() }));
    const db = as('mallory');
    await assertFails(getDoc(doc(db, `tenants/${T}/ble_keys/A001`)));
    await assertFails(getDoc(doc(db, `tenants/${T}/students/A001`)));
    await assertFails(getDocs(query(collection(db, `tenants/${T}/attendance_receipts`), where('rollNumber', '==', 'A001'))));
    await assertFails(getDoc(doc(db, `tenants/${T}/active_sessions/s1/seen/A001`)));
  });

  test("cannot write another student's roster entry", async () => {
    await assertFails(setDoc(doc(as('bob'), `tenants/${T}/students/A001`), { linkedUserId: 'bob' }, { merge: true }));
    await assertFails(updateDoc(doc(as('bob'), `tenants/${T}/students/A001`), { name: 'Hacked' }));
  });

  test('cannot mark themselves present', async () => {
    await assertFails(updateDoc(doc(as('alice'), `tenants/${T}/students/A001`), { lastAttendanceStatus: 'present', lastAttendanceRecordId: 'fake' }));
  });

  test('can claim an unlinked roster entry pre-added by an admin (app write shape)', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/cara'), { uid: 'cara', tenantId: T, role: 'student', rollNumber: 'C003', isActive: true, createdAt: now() }));
    const db = as('cara');
    await assertFails(getDoc(doc(db, `tenants/${T}/ble_keys/C003`)), 'no key before linking');
    await assertSucceeds(setDoc(doc(db, `tenants/${T}/students/C003`), {
      rollNumber: 'C003', name: 'Cara', linkedUserId: 'cara', tenantId: T, updatedAt: serverTimestamp(),
    }, { merge: true }));
    await assertSucceeds(getDoc(doc(db, `tenants/${T}/ble_keys/C003`)));
  });

  test('can create their own roster entry when none exists (app write shape)', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/dan'), { uid: 'dan', tenantId: T, role: 'student', rollNumber: 'D004', isActive: true, createdAt: now() }));
    await assertSucceeds(setDoc(doc(as('dan'), `tenants/${T}/students/D004`), {
      rollNumber: 'D004', name: 'Dan', linkedUserId: 'dan', tenantId: T, updatedAt: serverTimestamp(),
    }, { merge: true }));
  });

  test('a linked student can rename themselves (app write shape)', async () => {
    await assertSucceeds(setDoc(doc(as('alice'), `tenants/${T}/students/A001`), {
      rollNumber: 'A001', name: 'Alice Brown', linkedUserId: 'alice', tenantId: T, updatedAt: serverTimestamp(),
    }, { merge: true }));
  });
});

// ─────────────────────────── 14c: roll number change ───────────────────────────
describe('14c – a student cannot change their roll number to read others', () => {
  test('cannot edit rollNumber on their profile', async () => {
    await assertFails(updateDoc(doc(as('alice'), 'users/alice'), { rollNumber: 'B002' }));
  });

  test('cannot delete and re-register later with a different roll', async () => {
    await assertFails(deleteDoc(doc(as('alice'), 'users/alice')));
  });

  test('a fresh sign-up may roll itself back (roll number taken)', async () => {
    await env.withSecurityRulesDisabled((ctx) =>
      setDoc(doc(ctx.firestore(), 'users/fresh'), { uid: 'fresh', tenantId: T, role: 'student', rollNumber: 'A001', isActive: true, createdAt: now() }));
    await assertSucceeds(deleteDoc(doc(as('fresh'), 'users/fresh')));
  });

  test('admins and teachers can never be deleted by themselves', async () => {
    await assertFails(deleteDoc(doc(as('teacher'), 'users/teacher')));
  });

  test("students read only their own receipts", async () => {
    const db = as('alice');
    await assertSucceeds(getDocs(query(collection(db, `tenants/${T}/attendance_receipts`), where('rollNumber', '==', 'A001'))));
    await assertFails(getDocs(query(collection(db, `tenants/${T}/attendance_receipts`), where('rollNumber', '==', 'B002'))));
    await assertFails(getDocs(collection(db, `tenants/${T}/attendance_receipts`)));
    await assertFails(getDoc(doc(db, `tenants/${T}/attendance_receipts/r1_B002`)));
  });

  test('students read only their own key, record and seen marker', async () => {
    const db = as('alice');
    await assertSucceeds(getDoc(doc(db, `tenants/${T}/ble_keys/A001`)));
    await assertSucceeds(getDoc(doc(db, `tenants/${T}/students/A001`)));
    await assertSucceeds(getDoc(doc(db, `tenants/${T}/active_sessions/s1/seen/A001`)));
    await assertFails(getDoc(doc(db, `tenants/${T}/ble_keys/C003`)));
    await assertFails(getDoc(doc(db, `tenants/${T}/students/B002`)));
    await assertFails(getDocs(collection(db, `tenants/${T}/students`)));
  });
});

// ─────────────────────────── keys, attendance, sessions ───────────────────────────
describe('BLE keys', () => {
  test('only staff can read the institution key', async () => {
    await assertSucceeds(getDoc(doc(as('teacher'), `tenants/${T}/secure/ble`)));
    await assertFails(getDoc(doc(as('alice'), `tenants/${T}/secure/ble`)));
    await assertFails(getDoc(doc(as('pending'), `tenants/${T}/secure/ble`)));
    await assertFails(getDoc(doc(as('otherAdmin'), `tenants/${T}/secure/ble`)));
  });

  test('only admins can rotate it; teachers can create it once', async () => {
    await assertFails(setDoc(doc(as('teacher'), `tenants/${T}/secure/ble`), { key: 'k2', version: 2 }));
    await assertSucceeds(setDoc(doc(as('admin'), `tenants/${T}/secure/ble`), { key: 'k2', version: 2 }));
  });

  test('students cannot write keys; staff provision them', async () => {
    await assertFails(setDoc(doc(as('alice'), `tenants/${T}/ble_keys/A001`), { key: 'mine', version: 9 }));
    await assertSucceeds(setDoc(doc(as('teacher'), `tenants/${T}/ble_keys/B002`), { key: 'bob-key', version: 1 }));
  });
});

describe('attendance records & receipts', () => {
  const record = (teacherId) => ({
    id: 'r2', tenantId: T, sessionId: 's1', classId: 'c', classLabel: 'Maths', teacherId,
    createdAt: '2026-12-08T10:00:00Z', presentCount: 1, students: [{ rollNumber: 'A001' }], auditLogs: [],
  });

  test('teachers can save attendance as themselves', async () => {
    await assertSucceeds(setDoc(doc(as('teacher'), `tenants/${T}/attendance/r2`), record('teacher'), { merge: true }));
  });

  test('teachers cannot save attendance as someone else', async () => {
    await assertFails(setDoc(doc(as('teacher'), `tenants/${T}/attendance/r2`), record('admin')));
  });

  test('students and deactivated or pending staff cannot save attendance', async () => {
    await assertFails(setDoc(doc(as('alice'), `tenants/${T}/attendance/r2`), record('alice')));
    await assertFails(setDoc(doc(as('retired'), `tenants/${T}/attendance/r2`), record('retired')));
    await assertFails(setDoc(doc(as('pending'), `tenants/${T}/attendance/r2`), record('pending')));
  });

  test('students cannot forge receipts', async () => {
    await assertFails(setDoc(doc(as('alice'), `tenants/${T}/attendance_receipts/x_A001`), { rollNumber: 'A001', teacherId: 'alice' }));
  });

  test('records are never deleted', async () => {
    await assertFails(deleteDoc(doc(as('admin'), `tenants/${T}/attendance_receipts/r1_A001`)));
  });

  test('staff cannot write into another institution', async () => {
    await assertFails(setDoc(doc(as('otherAdmin'), `tenants/${T}/attendance/r9`), { ...record('otherAdmin'), id: 'r9' }));
  });
});

describe('sessions & "teacher sees you" markers', () => {
  test('students can see open sessions but not open them', async () => {
    await assertSucceeds(getDocs(query(collection(as('alice'), `tenants/${T}/active_sessions`), where('isActive', '==', true))));
    await assertFails(setDoc(doc(as('alice'), `tenants/${T}/active_sessions/s9`), { teacherId: 'alice', isActive: true }));
  });

  test('teachers open sessions as themselves only', async () => {
    await assertSucceeds(setDoc(doc(as('teacher'), `tenants/${T}/active_sessions/s9`), { id: 's9', teacherId: 'teacher', isActive: true, requiresCode: true }));
    await assertFails(setDoc(doc(as('teacher'), `tenants/${T}/active_sessions/s8`), { id: 's8', teacherId: 'admin', isActive: true }));
  });

  test('only staff write seen markers', async () => {
    await assertSucceeds(setDoc(doc(as('teacher'), `tenants/${T}/active_sessions/s1/seen/B002`), { seenAt: serverTimestamp(), teacherId: 'teacher' }));
    await assertFails(setDoc(doc(as('bob'), `tenants/${T}/active_sessions/s1/seen/B002`), { seenAt: serverTimestamp() }));
  });

  test('outsiders see nothing', async () => {
    await assertFails(getDocs(collection(as('otherAdmin'), `tenants/${T}/active_sessions`)));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), `tenants/${T}/active_sessions/s1`)));
  });
});
