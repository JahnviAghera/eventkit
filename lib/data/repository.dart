import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../main.dart';

class EventKitRepository {
  EventKitRepository(this.db);
  final FirebaseFirestore db;
  CollectionReference<Map<String, dynamic>> get organizations => db.collection('organizations');
  CollectionReference<Map<String, dynamic>> get events => db.collection('events');

  Stream<QuerySnapshot<Map<String, dynamic>>> watchOrganizations(String uid) =>
    organizations.where('memberIds', arrayContains: uid).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchEvents(String organizationId) =>
    events.where('organizationId', isEqualTo: organizationId).orderBy('startsAt').snapshots();

  Future<String> createOrganization({required String name, required String uid, required String language}) async {
    final ref = organizations.doc();
    final now = FieldValue.serverTimestamp();
    final batch = db.batch();
    batch.set(ref, {
      'organizationId': ref.id, 'name': name.trim(), 'logoUrl': '',
      'brandColor': 0xff6750a4, 'accentColor': 0xffe6b566, 'upiId': '',
      'defaultLanguage': language, 'accessMode': 'open', 'memberIds': [uid],
      'createdBy': uid, 'createdAt': now, 'updatedAt': now,
    });
    batch.set(ref.collection('members').doc(uid), {
      'organizationId': ref.id, 'userId': uid, 'role': 'owner', 'status': 'active',
      'createdBy': uid, 'createdAt': now, 'updatedAt': now,
    });
    await batch.commit();
    return ref.id;
  }
}

final repositoryProvider = Provider((ref) => EventKitRepository(ref.watch(firestoreProvider)));
final organizationsProvider = StreamProvider.family((ref, String uid) => ref.watch(repositoryProvider).watchOrganizations(uid));
final eventsProvider = StreamProvider.family((ref, String orgId) => ref.watch(repositoryProvider).watchEvents(orgId));
