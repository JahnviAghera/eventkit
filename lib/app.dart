import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/router.dart';
import 'core/theme.dart';

class EventKitApp extends ConsumerWidget {
  const EventKitApp({super.key, this.startupError});
  final Object? startupError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (startupError != null) {
      return MaterialApp(home: _SetupError(error: startupError.toString()));
    }
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'EventKit', debugShowCheckedModeBanner: false,
      theme: buildTheme(), routerConfig: router,
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('gu')],
    );
  }
}

class _SetupError extends StatelessWidget {
  const _SetupError({required this.error});
  final String error;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Padding(
      padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.event_available, size: 56, color: Color(0xff6750a4)),
        const SizedBox(height: 16), const Text('Connect your Firebase project', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10), const Text('Run `flutterfire configure` and add the generated platform configuration before starting EventKit.'),
        const SizedBox(height: 12), SelectableText(error, style: const TextStyle(fontSize: 11)),
      ]),
    ))),
  );
}
