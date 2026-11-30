import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/repository.dart';
import '../../main.dart';

class CreateOrgPage extends ConsumerStatefulWidget { const CreateOrgPage({super.key}); @override ConsumerState<CreateOrgPage> createState() => _CreateOrgPageState(); }
class _CreateOrgPageState extends ConsumerState<CreateOrgPage> {
 final _name = TextEditingController(); String _language = 'en'; bool _busy = false;
 @override Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Create organization')), body: ListView(padding: const EdgeInsets.all(24), children: [const Text('Make a home for your community', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)), const SizedBox(height: 20), TextField(controller: _name, decoration: const InputDecoration(labelText: 'Organization name', hintText: 'e.g. Sunrise Community')), const SizedBox(height: 14), DropdownButtonFormField(value: _language, decoration: const InputDecoration(labelText: 'Default language'), items: const [DropdownMenuItem(value: 'en', child: Text('English')), DropdownMenuItem(value: 'hi', child: Text('हिन्दी')), DropdownMenuItem(value: 'gu', child: Text('ગુજરાતી'))], onChanged: (v) => setState(() => _language = v ?? 'en')), const SizedBox(height: 22), FilledButton(onPressed: _busy ? null : () async { final user = ref.read(currentUserProvider).valueOrNull; if (user == null || _name.text.trim().isEmpty) return; setState(() => _busy = true); try { await ref.read(repositoryProvider).createOrganization(name: _name.text, uid: user.uid, language: _language); if (context.mounted) Navigator.of(context).pop(); } catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create organization: $e'))); } finally { if (mounted) setState(() => _busy = false); } }, child: Text(_busy ? 'Creating…' : 'Create organization'))]));
}
