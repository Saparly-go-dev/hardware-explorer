import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../auth/validators.dart';
import '../../widgets/auth_widgets.dart';

/// Сброс пароля: Firebase отправляет письмо со ссылкой.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _loading = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final ok = await runAuthAction(context,
        () => context.read<AuthState>().service!.sendPasswordReset(_email.text));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _sent = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Сброс пароля')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _sent
              ? Column(children: [
                  Icon(Icons.mark_email_read_outlined,
                      size: 72, color: theme.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text('Письмо отправлено', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                    'Если аккаунт с адресом ${_email.text.trim()} существует, '
                    'на него придёт ссылка для смены пароля. '
                    'Проверьте также папку «Спам».',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Вернуться ко входу'),
                  ),
                ])
              : Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Введите email, указанный при регистрации. '
                          'Мы отправим ссылку для создания нового пароля.'),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        validator: Validators.email,
                        onFieldSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 24),
                      LoadingButton(
                          loading: _loading,
                          onPressed: _send,
                          label: 'Отправить ссылку'),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
