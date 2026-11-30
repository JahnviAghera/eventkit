import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../main.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _phone = TextEditingController(); final _otp = TextEditingController();
  String? _verificationId; bool _busy = false; String? _error;
  Future<void> _sendCode() async {
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(authProvider).verifyPhoneNumber(
        phoneNumber: _phone.text.trim(), timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async => ref.read(authProvider).signInWithCredential(credential),
        verificationFailed: (e) => setState(() => _error = e.message),
        codeSent: (id, _) => setState(() => _verificationId = id),
        codeAutoRetrievalTimeout: (id) => _verificationId = id,
      );
    } catch (e) { setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _verify() async {
    final id = _verificationId; if (id == null) return;
    setState(() { _busy = true; _error = null; });
    try { await ref.read(authProvider).signInWithCredential(PhoneAuthProvider.credential(verificationId: id, smsCode: _otp.text.trim())); }
    catch (e) { setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: SingleChildScrollView(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 460), child: Padding(padding: const EdgeInsets.all(28), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Icon(Icons.event_available, size: 62, color: Color(0xff6750a4)), const SizedBox(height: 12),
      const Text('EventKit', textAlign: TextAlign.center, style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
      const Text('Bring your community together', textAlign: TextAlign.center), const SizedBox(height: 32),
      TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone number', hintText: '+91 98765 43210')),
      if (_verificationId != null) ...[const SizedBox(height: 12), TextField(controller: _otp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Verification code'))],
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 18), FilledButton(onPressed: _busy ? null : (_verificationId == null ? _sendCode : _verify), child: Text(_busy ? 'Please wait…' : (_verificationId == null ? 'Send sign-in code' : 'Verify and continue'))),
      const SizedBox(height: 12), const Text('By continuing, you agree to your organization’s privacy policies.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
    ])),
  ))));
}
