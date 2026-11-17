import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../auth/validators.dart';
import '../../widgets/auth_widgets.dart';
import 'sign_in_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _googleLoading = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final ok = await runAuthAction(
      context,
      () => context.read<AuthState>().service!.signUpWithEmail(
            name: _name.text,
            email: _email.text,
            password: _password.text,
          ),
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Аккаунт создан. Письмо для подтверждения '
            'отправлено на ${_email.text.trim()}'),
      ));
      closeAuthFlow(context);
    }
  }

  Future<void> _signUpWithGoogle() async {
    setState(() => _googleLoading = true);
    final ok = await runAuthAction(
        context, () => context.read<AuthState>().service!.signInWithGoogle());
    if (!mounted) return;
    setState(() => _googleLoading = false);
    if (ok) closeAuthFlow(context);
  }

  @override
  Widget build(BuildContext context) {
    final isGuest = context.select<AuthState, bool>((a) => a.user?.isAnonymous ?? false);
    final busy = _loading || _googleLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Регистрация')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isGuest) ...[
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.cloud_upload_outlined),
                        title: Text('Ваше избранное сохранится'),
                        subtitle: Text('Гостевой профиль станет полноценным '
                            'аккаунтом, данные синхронизируются в облаке.'),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    textInputAction: TextInputAction.next,
                    validator: Validators.displayName,
                    decoration: const InputDecoration(
                      labelText: 'Имя',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    validator: Validators.email,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    controller: _password,
                    validator: Validators.password,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Text(
                      'Не менее ${Validators.minPasswordLength} символов, буквы и цифры',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    controller: _confirm,
                    label: 'Повторите пароль',
                    validator: Validators.confirmPassword(() => _password.text),
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: _signUp,
                  ),
                  const SizedBox(height: 24),
                  LoadingButton(
                    loading: _loading,
                    onPressed: busy ? null : _signUp,
                    label: 'Создать аккаунт',
                  ),
                  const OrDivider(),
                  LoadingButton(
                    loading: _googleLoading,
                    filled: false,
                    onPressed: busy ? null : _signUpWithGoogle,
                    icon: const Icon(Icons.g_mobiledata, size: 28),
                    label: 'Продолжить с Google',
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const SignInScreen())),
                    child: const Text('Уже есть аккаунт? Войти'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
