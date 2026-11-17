import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_state.dart';
import '../../auth/validators.dart';
import '../../widgets/auth_widgets.dart';
import 'reset_password_screen.dart';
import 'sign_up_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _googleLoading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final ok = await runAuthAction(
        context,
        () => context
            .read<AuthState>()
            .service!
            .signInWithEmail(_email.text, _password.text));
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) closeAuthFlow(context);
  }

  Future<void> _signInWithGoogle() async {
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
      appBar: AppBar(title: const Text('Вход')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isGuest)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.info_outline),
                        title: Text('Вы сейчас гость'),
                        subtitle: Text('Избранное гостя не перенесётся в '
                            'существующий аккаунт. Чтобы сохранить его, '
                            'выберите «Создать аккаунт».'),
                      ),
                    ),
                  if (isGuest) const SizedBox(height: 16),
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
                    // При входе проверяем только, что поле не пустое.
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Введите пароль' : null,
                    onSubmitted: _signIn,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) =>
                                  ResetPasswordScreen(initialEmail: _email.text))),
                      child: const Text('Забыли пароль?'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  LoadingButton(
                    loading: _loading,
                    onPressed: busy ? null : _signIn,
                    label: 'Войти',
                  ),
                  const OrDivider(),
                  LoadingButton(
                    loading: _googleLoading,
                    filled: false,
                    onPressed: busy ? null : _signInWithGoogle,
                    icon: const Icon(Icons.g_mobiledata, size: 28),
                    label: 'Войти через Google',
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.of(context).pushReplacement(
                            MaterialPageRoute(builder: (_) => const SignUpScreen())),
                    child: const Text('Нет аккаунта? Зарегистрироваться'),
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
