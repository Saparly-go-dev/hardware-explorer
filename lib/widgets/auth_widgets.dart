import 'package:flutter/material.dart';

import '../auth/auth_errors.dart';

/// Выполняет действие входа/регистрации: показывает ошибку в SnackBar.
/// Возвращает true при успехе.
Future<bool> runAuthAction(
    BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } catch (e) {
    final failure = AuthFailure.from(e);
    if (failure.code != 'canceled') {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
    }
    return false;
  }
}

/// Закрывает экраны входа и возвращает к корню приложения.
void closeAuthFlow(BuildContext context) =>
    Navigator.of(context).popUntil((route) => route.isFirst);

/// Поле пароля с кнопкой «показать/скрыть».
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Пароль',
    this.validator,
    this.textInputAction = TextInputAction.done,
    this.onSubmitted,
    this.autofillHints = const [AutofillHints.password],
  });

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final TextInputAction textInputAction;
  final VoidCallback? onSubmitted;
  final Iterable<String> autofillHints;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscure,
      validator: widget.validator,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline),
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Показать пароль' : 'Скрыть пароль',
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}

/// Кнопка с индикатором загрузки.
class LoadingButton extends StatelessWidget {
  const LoadingButton({
    super.key,
    required this.loading,
    required this.onPressed,
    required this.label,
    this.icon,
    this.filled = true,
  });

  final bool loading;
  final VoidCallback? onPressed;
  final String label;
  final Widget? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(label);
    final onTap = loading ? null : onPressed;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
    );
    if (filled) {
      return icon == null || loading
          ? FilledButton(onPressed: onTap, style: style, child: child)
          : FilledButton.icon(onPressed: onTap, style: style, icon: icon, label: child);
    }
    return icon == null || loading
        ? OutlinedButton(onPressed: onTap, style: style, child: child)
        : OutlinedButton.icon(onPressed: onTap, style: style, icon: icon, label: child);
  }
}

/// Разделитель «или».
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(children: [
          const Expanded(child: Divider()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('или', style: Theme.of(context).textTheme.bodySmall),
          ),
          const Expanded(child: Divider()),
        ]),
      );
}
