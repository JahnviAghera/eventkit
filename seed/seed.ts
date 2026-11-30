import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, Timestamp, FieldValue } from 'firebase-admin/firestore';
import data from './sample-data.json';
initializeApp({ credential: applicationDefault() });
const db = getFirestore();
async function seed() {
  const batch = db.batch();
  for (const org of data.organizations) batch.set(db.collection('organizations').doc(org.id), { ...org, organizationId: org.id, memberIds: [], createdBy: 'seed', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
  for (const event of data.events) batch.set(db.collection('events').doc(event.id), { ...event, startsAt: Timestamp.fromDate(new Date(event.startsAt)), createdBy: 'seed', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
  await batch.commit(); console.log(`Seeded ${data.organizations.length} organizations and ${data.events.length} events.`);
}
seed().catch((error) => { console.error(error); process.exitCode = 1; });
