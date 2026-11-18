import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/auth_service.dart';
import '../auth/auth_state.dart';
import '../auth/validators.dart';
import '../data/hardware_repository.dart';
import '../main.dart';
import '../state/app_state.dart';
import '../widgets/auth_widgets.dart';
import 'auth/sign_in_screen.dart';
import 'auth/sign_up_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (auth.isOffline)
            const _OfflineCard()
          else if (auth.isGuest)
            const _GuestCard()
          else
            const _AccountCard(),
          const SizedBox(height: 16),
          _PermissionsCard(auth: auth),
          if (auth.canManageCatalog) ...[
            const SizedBox(height: 16),
            const _AdminCard(),
          ],
          if (!auth.isOffline) ...[
            const SizedBox(height: 16),
            const _ActionsCard(),
          ],
        ],
      ),
    );
  }
}

class _OfflineCard extends StatelessWidget {
  const _OfflineCard();

  @override
  Widget build(BuildContext context) => const Card(
        child: ListTile(
          leading: Icon(Icons.cloud_off),
          title: Text('Офлайн-режим'),
          subtitle: Text('Firebase недоступен: вход и синхронизация '
              'отключены, данные хранятся на устройстве.'),
        ),
      );
}

class _GuestCard extends StatelessWidget {
  const _GuestCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 28,
                child: const Icon(Icons.person_outline, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Гость', style: theme.textTheme.titleLarge),
                  Text('Создайте аккаунт, чтобы сохранить избранное в облаке '
                      'и собирать конфигурации ПК',
                      style: theme.textTheme.bodySmall),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SignUpScreen())),
              child: const Text('Создать аккаунт'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SignInScreen())),
              child: const Text('Войти в существующий'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(AuthService s) action,
      {String? success}) async {
    final auth = context.read<AuthState>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final ok = await runAuthAction(context, () => action(auth.service!));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && success != null) {
      messenger.showSnackBar(SnackBar(content: Text(success)));
    }
  }

  Future<void> _editName(String current) async {
    final controller = TextEditingController(text: current);
    final formKey = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Имя'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            validator: Validators.displayName,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, controller.text);
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name != null) await _run((s) => s.updateDisplayName(name));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final user = auth.user!;
    final theme = Theme.of(context);
    final name = (user.displayName?.isNotEmpty ?? false)
        ? user.displayName!
        : (user.email ?? 'Пользователь');
    final isPasswordAccount =
        user.providerData.any((p) => p.providerId == 'password');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 28,
                backgroundImage:
                    user.photoURL != null ? NetworkImage(user.photoURL!) : null,
                child: user.photoURL == null
                    ? Text(name.characters.first.toUpperCase(),
                        style: theme.textTheme.titleLarge)
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(name,
                          style: theme.textTheme.titleLarge,
                          overflow: TextOverflow.ellipsis),
                    ),
                    IconButton(
                      tooltip: 'Изменить имя',
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: _busy ? null : () => _editName(user.displayName ?? ''),
                    ),
                  ]),
                  Text(user.email ?? '', style: theme.textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                          auth.isAdmin ? Icons.admin_panel_settings : Icons.person,
                          size: 16),
                      label: Text(auth.role.title),
                    ),
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                          user.emailVerified ? Icons.verified : Icons.error_outline,
                          size: 16,
                          color: user.emailVerified ? Colors.green : theme.colorScheme.error),
                      label: Text(user.emailVerified
                          ? 'Email подтверждён'
                          : 'Email не подтверждён'),
                    ),
                  ]),
                ]),
              ),
            ]),
            if (!user.emailVerified) ...[
              const SizedBox(height: 12),
              Text('Мы отправили письмо со ссылкой на ${user.email}. '
                  'После подтверждения нажмите «Я подтвердил».',
                  style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run((s) => s.sendEmailVerification(),
                            success: 'Письмо отправлено повторно'),
                    child: const Text('Отправить снова'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : () => _run((s) => s.reloadUser()),
                    child: const Text('Я подтвердил'),
                  ),
                ),
              ]),
            ],
            if (isPasswordAccount) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.password),
                label: const Text('Сменить пароль'),
                onPressed: _busy
                    ? null
                    : () => _run((s) => s.sendPasswordReset(user.email!),
                        success: 'Ссылка для смены пароля отправлена на ${user.email}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Действия администратора (доступны только роли «Администратор»;
/// запись дополнительно проверяется правилами Firestore).
class _AdminCard extends StatefulWidget {
  const _AdminCard();

  @override
  State<_AdminCard> createState() => _AdminCardState();
}

class _AdminCardState extends State<_AdminCard> {
  bool _busy = false;

  Future<void> _upload() async {
    final repo = context.read<Backend>().repository;
    final catalog = context.read<CatalogState>();
    final messenger = ScaffoldMessenger.of(context);
    if (repo is! FirestoreHardwareRepository) return;
    setState(() => _busy = true);
    try {
      final count = await repo.uploadBundledCatalog();
      await catalog.load();
      messenger.showSnackBar(
          SnackBar(content: Text('Каталог обновлён в облаке: $count позиций')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не удалось обновить каталог: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: _busy
              ? const SizedBox.square(
                  dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.cloud_upload_outlined),
          title: const Text('Обновить каталог в облаке'),
          subtitle: const Text('Выгрузить в Firestore все позиции и 3D-модели '
              'из текущей версии приложения'),
          enabled: !_busy,
          onTap: _upload,
        ),
      );
}

/// Наглядно показывает, что разрешено текущей роли (авторизация).
class _PermissionsCard extends StatelessWidget {
  const _PermissionsCard({required this.auth});

  final AuthState auth;

  @override
  Widget build(BuildContext context) {
    Widget row(String title, bool allowed) => ListTile(
          dense: true,
          leading: Icon(allowed ? Icons.check_circle : Icons.lock_outline,
              color: allowed ? Colors.green : Theme.of(context).colorScheme.outline),
          title: Text(title),
        );

    return Card(
      child: Column(children: [
        ListTile(
          title: const Text('Доступные возможности'),
          subtitle: Text('Роль: ${auth.isOffline ? 'офлайн' : auth.role.title}'),
        ),
        row('Каталог, 3D и AR', true),
        row('Избранное и сравнение', true),
        row('Синхронизация избранного в облаке', auth.canSyncFavorites),
        row('Сохранение сборок ПК', auth.canSaveBuilds),
        row('Управление каталогом', auth.canManageCatalog),
      ]),
    );
  }
}

class _ActionsCard extends StatelessWidget {
  const _ActionsCard();

  Future<void> _signOut(BuildContext context) async {
    final auth = context.read<AuthState>();
    if (auth.isGuest) {
      final confirmed = await _confirm(context,
          title: 'Выйти из гостевого режима?',
          message: 'Избранное гостя останется только на этом устройстве '
              'и будет недоступно после выхода.',
          action: 'Выйти');
      if (!confirmed || !context.mounted) return;
    }
    await runAuthAction(context, () => auth.service!.signOut());
  }

  Future<void> _delete(BuildContext context) async {
    final auth = context.read<AuthState>();
    final confirmed = await _confirm(context,
        title: 'Удалить аккаунт?',
        message: 'Аккаунт, избранное и все ваши данные будут удалены '
            'без возможности восстановления.',
        action: 'Удалить',
        destructive: true);
    if (!confirmed || !context.mounted) return;
    await runAuthAction(context, () => auth.service!.deleteAccount());
  }

  Future<bool> _confirm(BuildContext context,
      {required String title,
      required String message,
      required String action,
      bool destructive = false}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final isGuest = context.select<AuthState, bool>((a) => a.isGuest);
    final error = Theme.of(context).colorScheme.error;
    return Card(
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Выйти'),
          onTap: () => _signOut(context),
        ),
        if (!isGuest)
          ListTile(
            leading: Icon(Icons.delete_forever, color: error),
            title: Text('Удалить аккаунт', style: TextStyle(color: error)),
            onTap: () => _delete(context),
          ),
      ]),
    );
  }
}
