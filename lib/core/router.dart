import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../main.dart';
import '../features/auth/auth_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/events/event_page.dart';
import '../features/admin/create_org_page.dart';

final routerProvider = Provider<GoRouter>((ref) => GoRouter(
  initialLocation: '/',
  redirect: (context, state) {
    final user = ref.read(currentUserProvider).valueOrNull;
    final onAuth = state.matchedLocation == '/login';
    if (user == null && !onAuth) return '/login';
    if (user != null && onAuth) return '/';
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (_, __) => const AuthScreen()),
    GoRoute(path: '/', builder: (_, __) => const AppShell()),
    GoRoute(path: '/events/:id', builder: (_, state) => EventPage(eventId: state.pathParameters['id']!)),
    GoRoute(path: '/organizations/new', builder: (_, __) => const CreateOrgPage()),
  ],
));
