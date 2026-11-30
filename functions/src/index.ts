import { initializeApp } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { logger } from 'firebase-functions';
import PDFDocument from 'pdfkit';
import { randomBytes } from 'node:crypto';

initializeApp();
const db = getFirestore();

export const createInvite = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const orgId = String(request.data.organizationId ?? '');
  const member = await db.doc(`organizations/${orgId}/members/${request.auth.uid}`).get();
  if (!member.exists || !['owner','admin'].includes(String(member.get('role')))) throw new HttpsError('permission-denied', 'Organization admin required.');
  const token = randomBytes(24).toString('base64url');
  const invite = { organizationId: orgId, token, role: ['member','volunteer'].includes(request.data.role) ? request.data.role : 'member', expiresAt: Date.now() + 7 * 86400000, createdBy: request.auth.uid, createdAt: FieldValue.serverTimestamp() };
  await db.doc(`organizations/${orgId}/invites/${token}`).set(invite);
  return { token, url: `https://eventkit.web.app/join/${token}` };
});

export const redeemInvite = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const token = String(request.data.token ?? '');
  const matches = await db.collectionGroup('invites').where('token', '==', token).limit(1).get();
  if (matches.empty) throw new HttpsError('not-found', 'Invite is invalid or expired.');
  const invite = matches.docs[0]; const value = invite.data();
  if (Number(value.expiresAt) < Date.now()) throw new HttpsError('deadline-exceeded', 'Invite has expired.');
  const orgId = String(value.organizationId); const uid = request.auth.uid;
  await db.doc(`organizations/${orgId}/members/${uid}`).set({ organizationId: orgId, userId: uid, role: value.role, status: 'active', createdBy: uid, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
  await db.doc(`organizations/${orgId}`).update({ memberIds: FieldValue.arrayUnion(uid), updatedAt: FieldValue.serverTimestamp() });
  return { organizationId: orgId };
});

export const createPass = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const registrationId = String(request.data.registrationId ?? '');
  const registration = await db.doc(`registrations/${registrationId}`).get();
  if (!registration.exists) throw new HttpsError('not-found', 'Registration not found.');
  const data = registration.data()!; const orgId = String(data.organizationId);
  const member = await db.doc(`organizations/${orgId}/members/${request.auth.uid}`).get();
  if (data.userId !== request.auth.uid && (!member.exists || !['owner','admin','organizer','volunteer'].includes(String(member.get('role'))))) throw new HttpsError('permission-denied', 'Cannot create this pass.');
  const code = randomBytes(16).toString('hex');
  await db.collection('passes').doc(registrationId).set({ organizationId: orgId, eventId: data.eventId, registrationId, userId: data.userId ?? null, code, status: 'active', createdBy: request.auth.uid, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
  return { code };
});

export const issueReceipt = onCall(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  const paymentId = String(request.data.paymentId ?? '');
  const payment = await db.doc(`payments/${paymentId}`).get();
  if (!payment.exists) throw new HttpsError('not-found', 'Payment not found.');
  const p = payment.data()!; const member = await db.doc(`organizations/${p.organizationId}/members/${request.auth.uid}`).get();
  if (p.userId !== request.auth.uid && (!member.exists || !['owner','admin','organizer','volunteer'].includes(String(member.get('role'))))) throw new HttpsError('permission-denied', 'Cannot access this receipt.');
  const receiptId = `receipt-${paymentId}`;
  const receiptRef = db.collection('receipts').doc(receiptId);
  await receiptRef.set({ organizationId: p.organizationId, paymentId, amount: p.amount, currency: p.currency ?? 'INR', status: 'issued', createdBy: request.auth.uid, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() }, { merge: true });
  const doc = new PDFDocument({ size: 'A5', margin: 40 }); const chunks: Buffer[] = [];
  doc.on('data', (chunk: Buffer) => chunks.push(chunk));
  const finished = new Promise<Buffer>((resolve) => doc.on('end', () => resolve(Buffer.concat(chunks))));
  doc.fontSize(22).text('EventKit payment receipt', { align: 'center' }).moveDown();
  doc.fontSize(12).text(`Receipt: ${receiptId}`).text(`Event: ${String(p.eventId)}`).text(`Amount: ${String(p.currency ?? 'INR')} ${String(p.amount)}`).text(`Payment method: ${String(p.method ?? 'online')}`).text(`Status: ${String(p.status ?? 'received')}`).moveDown().text('Thank you for supporting your community.');
  doc.end(); const pdf = await finished;
  const { getStorage } = await import('firebase-admin/storage');
  const file = getStorage().bucket().file(`receipts/${p.organizationId}/${receiptId}.pdf`);
  await file.save(pdf, { contentType: 'application/pdf', metadata: { cacheControl: 'private,max-age=3600' } });
  const [url] = await file.getSignedUrl({ action: 'read', expires: Date.now() + 7 * 86400000 });
  await receiptRef.update({ pdfUrl: url, updatedAt: FieldValue.serverTimestamp() });
  return { receiptId, url };
});

export const onPaymentReceived = onDocumentCreated('payments/{paymentId}', async (event) => {
  const payment = event.data?.data(); if (!payment || payment.status !== 'received') return;
  const eventRef = db.collection('events').doc(String(payment.eventId)); const eventDoc = await eventRef.get();
  const modules = eventDoc.get('enabledModules') ?? [];
  if (modules.includes('foodPass')) await db.collection('passes').doc(String(payment.registrationId ?? event.params.paymentId)).set({ organizationId: payment.organizationId, eventId: payment.eventId, registrationId: payment.registrationId, userId: payment.userId ?? null, foodPassIssued: true, status: 'active', createdBy: 'system', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() }, { merge: true });
  logger.info('Payment processed', { paymentId: event.params.paymentId });
});

export const sendEventReminders = onSchedule('every 60 minutes', async () => {
  const now = Date.now(); const from = new Date(now + 23 * 3600000); const to = new Date(now + 25 * 3600000);
  const events = await db.collection('events').where('startsAt', '>=', from).where('startsAt', '<=', to).get();
  for (const event of events.docs) {
    const data = event.data();
    const members = await db.collection(`organizations/${data.organizationId}/members`).where('status', '==', 'active').get();
    const batch = db.batch();
    for (const member of members.docs) batch.set(db.collection('notifications').doc(), { organizationId: data.organizationId, userId: member.id, eventId: event.id, title: 'Event reminder', body: `${data.title} is coming up tomorrow.`, read: false, createdBy: 'system', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
    await batch.commit();
  }
});
