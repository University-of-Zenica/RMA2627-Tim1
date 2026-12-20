import '../app/language.dart';

import 'package:flutter/material.dart';

import '../components/lostly_auth_layout.dart';
import '../components/lostly_link_row.dart';
import '../components/lostly_submit_button.dart';
import '../components/lostly_text_field.dart';
import '../models/lostly_user.dart';
import '../services/lostly_api_service.dart';
import 'forgot_password_screen.dart';
import 'home_screen.dart';
import 'admin_screen.dart';
import 'register_screen.dart';
import '../app/messages.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.apiService});

  final LostlyApiService? apiService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;

  LostlyApiService get _api => widget.apiService ?? LostlyApiService.shared;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      final user = await _api.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      _openHome(user);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _openHome(LostlyUser user) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => user.isAdmin
            ? AdminScreen(user: user, api: _api)
            : HomeScreen(user: user, apiService: _api),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LostlyAuthLayout(
      title: 'Dobro došli nazad',
      subtitle: 'Prijavite se da vidite svoje prijave, poklapanja i poruke.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            children: [
              LostlyTextField(
                label: 'Email',
                icon: Icons.mail_outline,
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: (value) => value == null || !value.contains('@')
                    ? 'Unesite ispravnu email adresu.'
                    : null,
              ),
              const SizedBox(height: 18),
              LostlyTextField(
                label: 'Lozinka',
                icon: Icons.lock_outline,
                controller: _passwordController,
                isPassword: true,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                validator: (value) =>
                    value == null || value.isEmpty ? 'Unesite lozinku.' : null,
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.open(const ForgotPasswordScreen()),
            child: const LocalizedText(
              'Zaboravljena lozinka?',
              'Forgot password?',
            ),
          ),
        ),
        const SizedBox(height: 32),
        LostlySubmitButton(
          isSubmitting: _isSubmitting,
          onPressed: _submit,
          label: 'Prijavi se',
        ),
        const SizedBox(height: 12),
        LostlyLinkRow(
          question: 'Novi ste na Lostlyju?',
          linkText: 'Kreirajte račun',
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const RegisterScreen()),
          ),
        ),
      ],
    );
  }
}
