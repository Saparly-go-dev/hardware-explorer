import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'auth/auth_service.dart';
import 'auth/auth_state.dart';
import 'data/hardware_repository.dart';
import 'firebase_options.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/home_screen.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backend = await Backend.init();
  runApp(HardwareExplorerApp(backend: backend));
}

/// Подключение к Firebase. Если он не настроен или недоступен —
/// приложение работает офлайн на локальном каталоге.
class Backend {
  const Backend._({this.db, this.auth});
  const Backend.offline() : this._();

  final FirebaseFirestore? db;
  final FirebaseAuth? auth;

  bool get isCloud => db != null;

  HardwareRepository get repository => db != null
      ? FirestoreHardwareRepository(db!)
      : const LocalHardwareRepository();

  AuthService? get authService =>
      auth != null && db != null ? AuthService(auth!, db!) : null;

  static Future<Backend> init() async {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
      return Backend._(
          db: FirebaseFirestore.instance, auth: FirebaseAuth.instance);
    } catch (e) {
      debugPrint('Firebase недоступен, офлайн-режим: $e');
      return const Backend.offline();
    }
  }
}

class HardwareExplorerApp extends StatelessWidget {
  const HardwareExplorerApp({super.key, required this.backend});

  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider.value(value: backend),
        ChangeNotifierProvider(create: (_) => AuthState(backend.authService)),
        ChangeNotifierProvider(
            create: (_) => CatalogState(backend.repository)..load()),
        // Избранное переключается вместе с пользователем.
        ChangeNotifierProxyProvider<AuthState, FavoritesState>(
          create: (_) => FavoritesState(backend.db),
          update: (_, auth, favorites) =>
              favorites!..bindUser(auth.uid, sync: auth.canSyncFavorites),
        ),
        ChangeNotifierProxyProvider<CatalogState, CompareState>(
          create: (_) => CompareState(),
          update: (_, catalog, compare) => compare!..refreshFrom(catalog),
        ),
      ],
      child: MaterialApp(
        title: '3D Hardware Explorer',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: const AuthGate(),
      ),
    );
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorSchemeSeed: const Color(0xFF0096FF),
        cardTheme: const CardThemeData(
          elevation: 0,
          clipBehavior: Clip.antiAlias,
        ),
      );
}

/// Пропускает в приложение только при наличии сессии
/// (гость, пользователь, администратор или офлайн-режим).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (!auth.initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return auth.hasSession ? const HomeScreen() : const WelcomeScreen();
  }
}
