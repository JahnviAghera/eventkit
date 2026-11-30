import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../main.dart';

class EventPage extends ConsumerWidget {
  const EventPage({super.key, required this.eventId}); final String eventId;
  @override Widget build(BuildContext context, WidgetRef ref) => Scaffold(appBar: AppBar(title: const Text('Event details')), body: FutureBuilder<DocumentSnapshot<Map<String,dynamic>>>(future: ref.read(firestoreProvider).collection('events').doc(eventId).get(), builder: (context, snap) { if (snap.hasError) return const Center(child: Text('Unable to load event.')); if (!snap.hasData) return const Center(child: CircularProgressIndicator()); final data = snap.data!.data(); if (data == null) return const Center(child: Text('Event not found.')); final modules = (data['enabledModules'] as List? ?? []).cast<String>(); return ListView(padding: const EdgeInsets.all(20), children: [Text(data['title'] ?? 'Event', style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 10), Text(data['description'] ?? 'Join us for this community event.'), const SizedBox(height: 18), if (data['venue'] != null) ListTile(leading: const Icon(Icons.location_on), title: Text(data['venue'])), if (modules.contains('rsvp')) FilledButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('RSVP form will be available after member sign-in.'))), child: const Text('RSVP')), const SizedBox(height: 12), Wrap(spacing: 8, runSpacing: 8, children: modules.map((m) => Chip(label: Text(m))).toList())]); }));
}
