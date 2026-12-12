import { onCall, HttpsError } from 'firebase-functions/v2/https';
import * as admin from 'firebase-admin';

admin.initializeApp();
const db = admin.firestore();
const auth = admin.auth();

async function assertMainAdmin(uid: string | undefined): Promise<void> {
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Authentication required.');
  }
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists || userDoc.data()?.role !== 'main_admin' || userDoc.data()?.status !== 'active') {
    throw new HttpsError('permission-denied', 'Only active Main Admin can perform this action.');
  }
}

/**
 * Resolves a Member's or Co-Admin's email from their normalized mobile number
 * so they can sign in via Firebase Auth without exposing the member directory.
 */
export const resolveMemberLoginEmail = onCall(async (request) => {
  const mobileNumber = String(request.data?.mobileNumber ?? '').replace(/[^0-9]/g, '');
  if (mobileNumber.length < 10) {
    throw new HttpsError('invalid-argument', 'Valid mobile number is required.');
  }

  const snap = await db
    .collection('users')
    .where('mobileNumber', '==', mobileNumber)
    .limit(1)
    .get();

  if (snap.empty) {
    throw new HttpsError('not-found', 'No account found for this mobile number.');
  }

  const userData = snap.docs[0].data();
  if (userData.status !== 'active') {
    throw new HttpsError('permission-denied', 'Account is inactive.');
  }

  return { email: userData.email };
});

/**
 * Creates a separate Co-Admin account with default permissions.
 * Restricted to Main Admin only.
 */
export const createCoAdminUser = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const name = String(request.data?.name ?? '').trim();
  const mobileNumber = String(request.data?.mobileNumber ?? '').replace(/[^0-9]/g, '');
  const email = String(request.data?.email ?? '').trim().toLowerCase();
  const password = String(request.data?.password ?? '');

  if (!name || mobileNumber.length < 10 || !email.includes('@') || password.length < 6) {
    throw new HttpsError('invalid-argument', 'Invalid Co-Admin details provided.');
  }

  const createdUser = await auth.createUser({
    email,
    password,
    displayName: name,
  });

  await auth.setCustomUserClaims(createdUser.uid, { role: 'co_admin' });

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.set(db.collection('users').doc(createdUser.uid), {
    role: 'co_admin',
    name,
    mobileNumber,
    email,
    status: 'active',
    createdAt: now,
    updatedAt: now,
  });

  batch.set(db.collection('roles_permissions').doc(createdUser.uid), {
    canAddMember: true,
    canEditMember: false,
    canToggleMemberStatus: false,
    canCreateEvent: false,
    canEditEvent: false,
    canCancelEvent: false,
    canTakeAttendance: true,
    canViewReports: false,
    canPrepareReminders: false,
  });

  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'co_admin_created',
    targetCollection: 'users',
    targetId: createdUser.uid,
    newValue: { name, email, mobileNumber, role: 'co_admin' },
    timestamp: now,
  });

  await batch.commit();
  return { uid: createdUser.uid };
});

/**
 * Updates Co-Admin permissions and records an immutable audit log entry.
 */
export const updateCoAdminPermissions = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const coAdminUid = String(request.data?.coAdminUid ?? '');
  const permissions = request.data?.permissions as Record<string, boolean> | undefined;
  if (!coAdminUid || !permissions) {
    throw new HttpsError('invalid-argument', 'coAdminUid and permissions are required.');
  }

  const permRef = db.collection('roles_permissions').doc(coAdminUid);
  const oldSnap = await permRef.get();

  const sanitized = {
    canAddMember: Boolean(permissions.canAddMember),
    canEditMember: Boolean(permissions.canEditMember),
    canToggleMemberStatus: Boolean(permissions.canToggleMemberStatus),
    canCreateEvent: Boolean(permissions.canCreateEvent),
    canEditEvent: Boolean(permissions.canEditEvent),
    canCancelEvent: Boolean(permissions.canCancelEvent),
    canTakeAttendance: Boolean(permissions.canTakeAttendance),
    canViewReports: Boolean(permissions.canViewReports),
    canPrepareReminders: Boolean(permissions.canPrepareReminders),
  };

  const batch = db.batch();
  batch.set(permRef, sanitized, { merge: true });
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'co_admin_permissions_updated',
    targetCollection: 'roles_permissions',
    targetId: coAdminUid,
    oldValue: oldSnap.data() ?? null,
    newValue: sanitized,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});

/**
 * Logs security events (failed logins, password resets) without ever logging passwords.
 */
export const logSecurityEvent = onCall(async (request) => {
  const eventType = String(request.data?.eventType ?? 'unknown');
  const identifier = String(request.data?.identifier ?? '');
  const reason = String(request.data?.reason ?? '');

  await db.collection('activity_logs').add({
    actorUid: request.auth?.uid ?? 'unauthenticated',
    actorRole: request.auth ? 'authenticated' : 'anonymous',
    action: eventType,
    targetCollection: 'security',
    targetId: identifier,
    reason,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { logged: true };
});

async function assertMemberPermission(
  uid: string | undefined,
  permKey: 'canAddMember' | 'canEditMember' | 'canToggleMemberStatus'
): Promise<'main_admin' | 'co_admin'> {
  if (!uid) throw new HttpsError('unauthenticated', 'Authentication required.');
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists || userDoc.data()?.status !== 'active') {
    throw new HttpsError('permission-denied', 'Account inactive.');
  }
  const role = userDoc.data()?.role;
  if (role === 'main_admin') return 'main_admin';
  if (role === 'co_admin') {
    const permDoc = await db.collection('roles_permissions').doc(uid).get();
    if (permDoc.data()?.[permKey] === true) return 'co_admin';
  }
  throw new HttpsError('permission-denied', `Missing permission: ${permKey}`);
}

async function createSingleMemberInternal(params: {
  actorUid: string;
  actorRole: string;
  fullName: string;
  mobileNumber: string;
  email: string;
  password: string;
  notes: string;
}): Promise<{ memberId: string; memberNumber: number }> {
  const dupMobile = await db
    .collection('members')
    .where('mobileNumber', '==', params.mobileNumber)
    .limit(1)
    .get();
  if (!dupMobile.empty) {
    throw new HttpsError('already-exists', 'Duplicate mobile number.');
  }

  const dupEmail = await db
    .collection('members')
    .where('email', '==', params.email)
    .limit(1)
    .get();
  if (!dupEmail.empty) {
    throw new HttpsError('already-exists', 'Duplicate email address.');
  }

  const authUser = await auth.createUser({
    email: params.email,
    password: params.password,
    displayName: params.fullName,
  });
  await auth.setCustomUserClaims(authUser.uid, { role: 'member' });

  const counterRef = db.collection('counters').doc('members');
  const memberRef = db.collection('members').doc();

  const memberNumber = await db.runTransaction(async (tx) => {
    const counterSnap = await tx.get(counterRef);
    const last = (counterSnap.data()?.lastNumber as number | undefined) ?? 0;
    const next = last + 1;
    tx.set(counterRef, { lastNumber: next }, { merge: true });

    const now = admin.firestore.FieldValue.serverTimestamp();
    tx.set(memberRef, {
      uid: authUser.uid,
      memberNumber: next,
      fullName: params.fullName,
      mobileNumber: params.mobileNumber,
      email: params.email,
      photoUrl: '',
      notes: params.notes,
      status: 'active',
      createdAt: now,
      updatedAt: now,
      createdBy: params.actorUid,
    });

    tx.set(db.collection('users').doc(authUser.uid), {
      role: 'member',
      memberId: memberRef.id,
      name: params.fullName,
      mobileNumber: params.mobileNumber,
      email: params.email,
      status: 'active',
      createdAt: now,
      updatedAt: now,
    });

    tx.set(db.collection('activity_logs').doc(), {
      actorUid: params.actorUid,
      actorRole: params.actorRole,
      action: 'member_added',
      targetCollection: 'members',
      targetId: memberRef.id,
      newValue: { memberNumber: next, fullName: params.fullName, mobileNumber: params.mobileNumber },
      timestamp: now,
    });

    return next;
  });

  return { memberId: memberRef.id, memberNumber };
}

export const createMemberAccount = onCall(async (request) => {
  const actorRole = await assertMemberPermission(request.auth?.uid, 'canAddMember');
  const fullName = String(request.data?.fullName ?? '').trim();
  const mobileNumber = String(request.data?.mobileNumber ?? '').replace(/[^0-9]/g, '');
  const email = String(request.data?.email ?? '').trim().toLowerCase();
  const initialPassword = String(request.data?.initialPassword ?? '');
  const notes = String(request.data?.notes ?? '').trim();

  if (!fullName || mobileNumber.length < 10 || !email.includes('@') || initialPassword.length < 6) {
    throw new HttpsError('invalid-argument', 'Invalid member details.');
  }

  return createSingleMemberInternal({
    actorUid: request.auth!.uid,
    actorRole,
    fullName,
    mobileNumber,
    email,
    password: initialPassword,
    notes,
  });
});

export const updateMemberDetails = onCall(async (request) => {
  const actorRole = await assertMemberPermission(request.auth?.uid, 'canEditMember');
  const memberId = String(request.data?.memberId ?? '');
  const fullName = String(request.data?.fullName ?? '').trim();
  const mobileNumber = String(request.data?.mobileNumber ?? '').replace(/[^0-9]/g, '');
  const email = String(request.data?.email ?? '').trim().toLowerCase();
  const notes = String(request.data?.notes ?? '').trim();
  const photoUrl = String(request.data?.photoUrl ?? '').trim();

  const memberRef = db.collection('members').doc(memberId);
  const snap = await memberRef.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Member not found.');
  const oldData = snap.data()!;

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.update(memberRef, {
    fullName,
    mobileNumber,
    email,
    notes,
    photoUrl,
    updatedAt: now,
  });
  if (oldData.uid) {
    batch.update(db.collection('users').doc(oldData.uid), {
      name: fullName,
      mobileNumber,
      email,
      updatedAt: now,
    });
  }
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole,
    action: 'member_updated',
    targetCollection: 'members',
    targetId: memberId,
    oldValue: { fullName: oldData.fullName, mobileNumber: oldData.mobileNumber, email: oldData.email },
    newValue: { fullName, mobileNumber, email },
    timestamp: now,
  });
  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});

export const toggleMemberStatus = onCall(async (request) => {
  const actorRole = await assertMemberPermission(request.auth?.uid, 'canToggleMemberStatus');
  const memberId = String(request.data?.memberId ?? '');
  const status = request.data?.status === 'inactive' ? 'inactive' : 'active';

  const memberRef = db.collection('members').doc(memberId);
  const snap = await memberRef.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Member not found.');
  const oldStatus = snap.data()?.status;
  const uid = snap.data()?.uid as string | undefined;

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.update(memberRef, { status, updatedAt: now });
  if (uid) {
    batch.update(db.collection('users').doc(uid), { status, updatedAt: now });
  }
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole,
    action: status === 'active' ? 'member_activated' : 'member_deactivated',
    targetCollection: 'members',
    targetId: memberId,
    oldValue: { status: oldStatus },
    newValue: { status },
    timestamp: now,
  });
  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});

export const importMembersBatch = onCall(async (request) => {
  const actorRole = await assertMemberPermission(request.auth?.uid, 'canAddMember');
  const rows = (request.data?.rows as Array<Record<string, string>> | undefined) ?? [];
  const defaultPassword = String(request.data?.defaultPassword ?? '');
  if (defaultPassword.length < 6) {
    throw new HttpsError('invalid-argument', 'Default password must be at least 6 characters.');
  }

  let importedCount = 0;
  for (const row of rows) {
    try {
      await createSingleMemberInternal({
        actorUid: request.auth!.uid,
        actorRole,
        fullName: String(row.fullName ?? '').trim(),
        mobileNumber: String(row.mobileNumber ?? '').replace(/[^0-9]/g, ''),
        email: String(row.email ?? '').trim().toLowerCase(),
        password: defaultPassword,
        notes: String(row.notes ?? '').trim(),
      });
      importedCount++;
    } catch {
      // Duplicate or invalid row skipped safely without aborting the batch
    }
  }
  return { importedCount };
});

async function assertEventOrAttendancePerm(
  uid: string | undefined,
  permKey: 'canCreateEvent' | 'canEditEvent' | 'canCancelEvent' | 'canTakeAttendance'
): Promise<'main_admin' | 'co_admin'> {
  if (!uid) throw new HttpsError('unauthenticated', 'Authentication required.');
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists || userDoc.data()?.status !== 'active') {
    throw new HttpsError('permission-denied', 'Account inactive.');
  }
  const role = userDoc.data()?.role;
  if (role === 'main_admin') return 'main_admin';
  if (role === 'co_admin') {
    const permDoc = await db.collection('roles_permissions').doc(uid).get();
    if (permDoc.data()?.[permKey] === true) return 'co_admin';
  }
  throw new HttpsError('permission-denied', `Missing permission: ${permKey}`);
}

export const createEventRecord = onCall(async (request) => {
  const actorRole = await assertEventOrAttendancePerm(request.auth?.uid, 'canCreateEvent');
  const name = String(request.data?.name ?? '').trim();
  const date = String(request.data?.date ?? '').trim();
  const time = String(request.data?.time ?? '').trim();
  const venue = String(request.data?.venue ?? '').trim();
  const description = String(request.data?.description ?? '').trim();

  if (!name || !date || !venue) {
    throw new HttpsError('invalid-argument', 'Name, date, and venue are required.');
  }

  const eventRef = db.collection('events').doc();
  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.set(eventRef, {
    name,
    date,
    time,
    venue,
    description,
    status: 'planned',
    attendanceStatus: 'not_started',
    createdBy: request.auth!.uid,
    createdAt: now,
    updatedAt: now,
  });
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole,
    action: 'event_created',
    targetCollection: 'events',
    targetId: eventRef.id,
    newValue: { name, date, time, venue },
    timestamp: now,
  });
  await batch.commit();
  return { eventId: eventRef.id };
});

export const updateEventRecord = onCall(async (request) => {
  const status = String(request.data?.status ?? 'planned');
  const permKey = status === 'cancelled' ? 'canCancelEvent' : 'canEditEvent';
  const actorRole = await assertEventOrAttendancePerm(request.auth?.uid, permKey);

  const eventId = String(request.data?.eventId ?? '');
  const eventRef = db.collection('events').doc(eventId);
  const snap = await eventRef.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Event not found.');

  const now = admin.firestore.FieldValue.serverTimestamp();
  const updated = {
    name: String(request.data?.name ?? '').trim(),
    date: String(request.data?.date ?? '').trim(),
    time: String(request.data?.time ?? '').trim(),
    venue: String(request.data?.venue ?? '').trim(),
    description: String(request.data?.description ?? '').trim(),
    status,
    updatedAt: now,
  };

  const batch = db.batch();
  batch.update(eventRef, updated);
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole,
    action: status === 'cancelled' ? 'event_cancelled' : 'event_updated',
    targetCollection: 'events',
    targetId: eventId,
    oldValue: snap.data(),
    newValue: updated,
    timestamp: now,
  });
  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});

export const saveEventAttendance = onCall(async (request) => {
  const actorRole = await assertEventOrAttendancePerm(request.auth?.uid, 'canTakeAttendance');
  const eventId = String(request.data?.eventId ?? '');
  const eventName = String(request.data?.eventName ?? '');
  const eventDate = String(request.data?.eventDate ?? '');
  const markCompleted = Boolean(request.data?.markCompleted);
  const entries = (request.data?.entries as Array<Record<string, unknown>> | undefined) ?? [];

  const eventRef = db.collection('events').doc(eventId);
  const eventSnap = await eventRef.get();
  if (!eventSnap.exists) throw new HttpsError('not-found', 'Event not found.');
  if (eventSnap.data()?.attendanceStatus === 'completed') {
    throw new HttpsError('failed-precondition', 'Completed attendance can only be edited by Main Admin.');
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();

  for (const entry of entries) {
    const memberId = String(entry.memberId ?? '');
    const status = String(entry.status ?? 'absent');
    const attendanceType = status === 'present' ? String(entry.attendanceType ?? 'offline') : null;
    const docId = `${eventId}_${memberId}`;

    batch.set(
      db.collection('attendance').doc(docId),
      {
        eventId,
        eventName,
        eventDate,
        memberId,
        memberNumber: Number(entry.memberNumber ?? 0),
        memberName: String(entry.memberName ?? ''),
        status,
        attendanceType,
        markedBy: request.auth!.uid,
        markedAt: now,
      },
      { merge: true }
    );
  }

  batch.update(eventRef, {
    attendanceStatus: markCompleted ? 'completed' : 'in_progress',
    status: markCompleted ? 'completed' : eventSnap.data()?.status,
    updatedAt: now,
  });

  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole,
    action: 'attendance_marked',
    targetCollection: 'events',
    targetId: eventId,
    newValue: { markCompleted, count: entries.length },
    timestamp: now,
  });

  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});

export const editPastAttendanceRecord = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const eventId = String(request.data?.eventId ?? '');
  const memberId = String(request.data?.memberId ?? '');
  const status = String(request.data?.status ?? 'absent');
  const attendanceType = status === 'present' ? String(request.data?.attendanceType ?? 'offline') : null;
  const reason = String(request.data?.reason ?? '').trim();

  if (!eventId || !memberId || !reason) {
    throw new HttpsError('invalid-argument', 'eventId, memberId, and reason are required.');
  }

  const docId = `${eventId}_${memberId}`;
  const ref = db.collection('attendance').doc(docId);
  const oldSnap = await ref.get();
  if (!oldSnap.exists) throw new HttpsError('not-found', 'Attendance record not found.');

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.update(ref, {
    status,
    attendanceType,
    updatedBy: request.auth!.uid,
    updatedAt: now,
    editReason: reason,
  });
  batch.set(db.collection('activity_logs').doc(), {
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'attendance_edited',
    targetCollection: 'attendance',
    targetId: docId,
    oldValue: {
      status: oldSnap.data()?.status,
      attendanceType: oldSnap.data()?.attendanceType ?? null,
    },
    newValue: { status, attendanceType },
    reason,
    timestamp: now,
  });

  await batch.commit();
  return { success: true };
});

const BACKUP_COLLECTIONS = [
  'members',
  'counters',
  'events',
  'attendance',
  'whatsapp_consent',
  'reminder_logs',
  'roles_permissions',
  'user_settings',
  'users',
] as const;

export const exportFullBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const collectionsData: Record<string, Record<string, unknown>> = {};
  const recordCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const snap = await db.collection(col).get();
    const docsMap: Record<string, unknown> = {};
    for (const doc of snap.docs) {
      docsMap[doc.id] = doc.data();
    }
    collectionsData[col] = docsMap;
    recordCounts[col] = snap.size;
  }

  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'backup_created',
    targetCollection: 'system',
    targetId: 'google_drive',
    newValue: recordCounts,
    timestamp: admin.firestore.FieldValue.serverTimestamp(),
  });

  return {
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    recordCounts,
    collections: collectionsData,
  };
});

export const restoreBackupSnapshot = onCall(async (request) => {
  await assertMainAdmin(request.auth?.uid);

  const snapshot = request.data?.snapshot as Record<string, unknown> | undefined;
  const driveFileId = String(request.data?.driveFileId ?? '');
  const fileName = String(request.data?.fileName ?? '');

  if (!snapshot || snapshot.schemaVersion !== 1 || typeof snapshot.collections !== 'object') {
    throw new HttpsError('invalid-argument', 'Invalid or corrupted backup snapshot.');
  }

  const collections = snapshot.collections as Record<string, Record<string, Record<string, unknown>>>;
  const restoredCounts: Record<string, number> = {};

  for (const col of BACKUP_COLLECTIONS) {
    const docsMap = collections[col];
    if (!docsMap || typeof docsMap !== 'object') continue;

    let count = 0;
    let batch = db.batch();
    for (const [docId, docData] of Object.entries(docsMap)) {
      batch.set(db.collection(col).doc(docId), docData, { merge: false });
      count++;
      if (count % 400 === 0) {
        await batch.commit();
        batch = db.batch();
      }
    }
    if (count % 400 !== 0) {
      await batch.commit();
    }
    restoredCounts[col] = count;
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await db.collection('backup_logs').add({
    type: 'restore',
    driveFileId,
    fileName,
    status: 'success',
    recordCounts: restoredCounts,
    performedBy: request.auth!.uid,
    timestamp: now,
  });
  await db.collection('activity_logs').add({
    actorUid: request.auth!.uid,
    actorRole: 'main_admin',
    action: 'restore_performed',
    targetCollection: 'system',
    targetId: driveFileId || fileName,
    newValue: restoredCounts,
    timestamp: now,
  });

  return { success: true, restoredCounts };
});
