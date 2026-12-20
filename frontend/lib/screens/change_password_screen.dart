import '../components/profile_surface.dart';

import '../app/language.dart';

import 'package:flutter/material.dart';

import '../services/lostly_api_service.dart';
import '../app/messages.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.apiService});

  final LostlyApiService apiService;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final current = _currentController.text;
    final password = _newController.text;
    if (password.length < 8) {
      _message('Nova lozinka mora imati najmanje 8 znakova.');
      return;
    }
    if (password != _confirmController.text) {
      _message('Lozinke se ne podudaraju.');
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.apiService.changePassword(
        currentPassword: current,
        newPassword: password,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on LostlyApiException catch (error) {
      if (mounted) _message(error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) => context.showMessage(message);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: AppBar(
      leading: const BackButton(),
      title: const LocalizedText(
        'Promijeni lozinku',
        'Change password',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _currentController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Trenutna lozinka'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _newController,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Nova lozinka'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _confirmController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Potvrdite novu lozinku',
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const LocalizedText('Sačuvaj lozinku', 'Save password'),
        ),
      ],
    ),
  );
}
