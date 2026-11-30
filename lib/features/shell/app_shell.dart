import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/repository.dart';
import '../../main.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override ConsumerState<AppShell> createState() => _AppShellState();
}
class _AppShellState extends ConsumerState<AppShell> {
  int _tab = 0; String? _orgId;
  @override Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final orgs = ref.watch(organizationsProvider(user.uid));
    return orgs.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('Could not load organizations. $e'))),
      data: (snapshot) {
        final docs = snapshot.docs;
        if (docs.isEmpty) return _NoOrganization(onCreate: () => context.push('/organizations/new'));
        final chosen = docs.where((d) => d.id == _orgId).firstOrNull ?? docs.first;
        _orgId = chosen.id;
        return Scaffold(
          appBar: AppBar(title: Text(chosen.data()['name'] ?? 'EventKit'), actions: [PopupMenuButton<String>(onSelected: (v) async { if (v == 'logout') await ref.read(authProvider).signOut(); }, itemBuilder: (_) => [const PopupMenuItem(value: 'logout', child: Text('Sign out'))])]),
          body: _tab == 0 ? _Home(orgId: chosen.id, uid: user.uid) : _tab == 1 ? _Events(orgId: chosen.id) : _InfoPage(title: ['Home','Events','People','Gallery','More'][_tab], icon: [Icons.home,Icons.event,Icons.people,Icons.photo_library,Icons.more_horiz][_tab]),
          floatingActionButton: _tab == 1 ? FloatingActionButton.extended(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Event creation UI is ready to connect.'))), icon: const Icon(Icons.add), label: const Text('New event')) : null,
          bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i), destinations: const [NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'), NavigationDestination(icon: Icon(Icons.event_outlined), label: 'Events'), NavigationDestination(icon: Icon(Icons.people_outline), label: 'People'), NavigationDestination(icon: Icon(Icons.photo_library_outlined), label: 'Gallery'), NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More')]),
        );
      },
    );
  }
}
class _NoOrganization extends StatelessWidget { const _NoOrganization({required this.onCreate}); final VoidCallback onCreate; @override Widget build(BuildContext context) => Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.groups, size: 56), const SizedBox(height: 16), const Text('Start with your organization', style: TextStyle(fontSize: 24)), const SizedBox(height: 8), const Text('Create an organization to manage events and invite your community.'), const SizedBox(height: 18), FilledButton.icon(onPressed: onCreate, icon: const Icon(Icons.add), label: const Text('Create organization'))])))); }
class _Home extends ConsumerWidget { const _Home({required this.orgId, required this.uid}); final String orgId, uid; @override Widget build(BuildContext context, WidgetRef ref) => ListView(padding: const EdgeInsets.all(20), children: [Text('Welcome back', style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 16), Card(child: ListTile(leading: const Icon(Icons.waving_hand_outlined), title: const Text('Your community, together'), subtitle: const Text('Events, updates and memories in one place.'))), const SizedBox(height: 12), const Text('Upcoming events', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), _EventList(orgId: orgId)]); }
class _Events extends StatelessWidget { const _Events({required this.orgId}); final String orgId; @override Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(20), children: [Text('Events', style: Theme.of(context).textTheme.headlineMedium), const SizedBox(height: 12), _EventList(orgId: orgId)]); }
class _EventList extends ConsumerWidget { const _EventList({required this.orgId}); final String orgId; @override Widget build(BuildContext context, WidgetRef ref) => ref.watch(eventsProvider(orgId)).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => Center(child: Text('Events unavailable: $e')), data: (s) => s.docs.isEmpty ? const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No events yet. Create one to bring everyone together.'))) : Column(children: s.docs.map((d) { final data = d.data(); final date = (data['startsAt'] as Timestamp?)?.toDate(); return Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.celebration)), title: Text(data['title'] ?? 'Untitled event'), subtitle: Text('${data['type'] ?? 'Community'}${date == null ? '' : ' · ${date.day}/${date.month}/${date.year}'}'), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/events/${d.id}'))); }).toList())); }
class _InfoPage extends StatelessWidget { const _InfoPage({required this.title, required this.icon}); final String title; final IconData icon; @override Widget build(BuildContext context) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 52, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 12), Text(title, style: Theme.of(context).textTheme.headlineMedium), const Text('This workspace is ready for your organization.') ])); }
