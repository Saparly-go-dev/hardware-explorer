import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/favorites_store.dart';
import 'data/hardware_repository.dart';
import 'firebase_options.dart';
import 'screens/home_screen.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backend = await Backend.init();
  runApp(HardwareExplorerApp(backend: backend));
}

/// Выбор источников данных: Firebase, если он настроен, иначе — локальные.
class Backend {
  Backend._(this.repository, this.favorites, {this.userId});

  final HardwareRepository repository;
  final FavoritesStore favorites;
  final String? userId;

  bool get isCloud => userId != null;

  static Future<Backend> init() async {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    } catch (e) {
      debugPrint('Firebase недоступен, офлайн-режим: $e');
      return Backend._(const LocalHardwareRepository(), LocalFavoritesStore());
    }

    final db = FirebaseFirestore.instance;
    try {
      final auth = FirebaseAuth.instance;
      final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
      return Backend._(
        FirestoreHardwareRepository(db),
        FirestoreFavoritesStore(db, user.uid),
        userId: user.uid,
      );
    } catch (e) {
      // Например, анонимный вход не включён в консоли Firebase:
      // каталог читаем из Firestore, избранное храним на устройстве.
      debugPrint('Вход не выполнен, избранное будет локальным: $e');
      return Backend._(FirestoreHardwareRepository(db), LocalFavoritesStore());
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
        ChangeNotifierProvider(
            create: (_) => CatalogState(backend.repository)..load()),
        ChangeNotifierProvider(
            create: (_) => FavoritesState(backend.favorites)..load()),
        ChangeNotifierProvider(create: (_) => CompareState()),
      ],
      child: MaterialApp(
        title: '3D Hardware Explorer',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        home: const HomeScreen(),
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
