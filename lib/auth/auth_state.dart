import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';

/// Текущий пользователь и его роль для всего приложения.
///
/// Если Firebase недоступен ([service] == null), приложение работает
/// в офлайн-режиме: пользователь считается гостем без входа.
class AuthState extends ChangeNotifier {
  AuthState(this.service) {
    if (service == null) {
      _initialized = true;
    } else {
      _sub = service!.userChanges().listen(_onUserChanged);
    }
  }

  final AuthService? service;
  StreamSubscription<User?>? _sub;

  User? _user;
  UserRole _role = UserRole.guest;
  bool _initialized = false;

  bool get isOffline => service == null;
  bool get initialized => _initialized;
  User? get user => _user;
  String? get uid => _user?.uid;
  UserRole get role => _role;

  /// Пускать ли пользователя в основное приложение.
  bool get hasSession => isOffline || _user != null;

  bool get isGuest => _role == UserRole.guest;
  bool get isAdmin => _role == UserRole.admin;

  /// Зарегистрированный пользователь с подтверждённым email
  /// (или вошедший через Google — там email подтверждён всегда).
  bool get isVerified =>
      _user != null && !_user!.isAnonymous && _user!.emailVerified;

  // ── Права (авторизация) ────────────────────────────────────────────
  bool get canSyncFavorites => _user != null && !_user!.isAnonymous;
  bool get canSaveBuilds => !isGuest && !isOffline;
  bool get canManageCatalog => isAdmin;

  Future<void> _onUserChanged(User? user) async {
    final roleChanged =
        user?.uid != _user?.uid || user?.isAnonymous != _user?.isAnonymous;
    final role = user == null
        ? UserRole.guest
        : roleChanged || !_initialized
        ? await service!.loadRole(user)
        : _role;
    if (service?.currentUser?.uid != user?.uid ||
        service?.currentUser?.isAnonymous != user?.isAnonymous) {
      return;
    }
    _user = user;
    _role = role;
    _initialized = true;
    notifyListeners();
  }

  /// Перечитать роль (например, после того как админ выдал права).
  Future<void> refreshRole() async {
    final user = _user;
    if (user == null || service == null) return;
    _role = await service!.loadRole(user);
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
