import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/hardware_item.dart';

/// Источник каталога комплектующих.
abstract class HardwareRepository {
  Future<List<HardwareItem>> fetchAll();

  /// Человекочитаемое название источника (для экрана «О приложении»).
  String get sourceName;
}

/// Каталог из файла assets/data/catalog.json — работает без интернета.
class LocalHardwareRepository implements HardwareRepository {
  const LocalHardwareRepository();

  static const assetPath = 'assets/data/catalog.json';

  @override
  String get sourceName => 'Локальный каталог';

  @override
  Future<List<HardwareItem>> fetchAll() async {
    final raw = await rootBundle.loadString(assetPath);
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => HardwareItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

/// Каталог из коллекции Cloud Firestore `components`.
///
/// Если коллекция пуста, при первом запуске она заполняется данными
/// из локального каталога (удобно для демонстрации).
class FirestoreHardwareRepository implements HardwareRepository {
  FirestoreHardwareRepository(this._db, {this.fallback = const LocalHardwareRepository()});

  final FirebaseFirestore _db;
  final LocalHardwareRepository fallback;

  CollectionReference<Map<String, dynamic>> get _components =>
      _db.collection('components');

  @override
  String get sourceName => 'Cloud Firestore';

  @override
  Future<List<HardwareItem>> fetchAll() async {
    try {
      var snapshot = await _components.get();
      if (snapshot.docs.isEmpty) {
        await _seed();
        snapshot = await _components.get();
      }
      return snapshot.docs
          .map((d) => HardwareItem.fromJson(d.data(), id: d.id))
          .toList();
    } on FirebaseException catch (e) {
      // Нет прав на запись (пользователь не вошёл) или нет сети без кэша —
      // показываем локальный каталог, чтобы приложение оставалось рабочим.
      debugPrint('Firestore: ${e.code}, используется локальный каталог');
      return fallback.fetchAll();
    }
  }

  Future<void> _seed() async {
    final items = await fallback.fetchAll();
    final batch = _db.batch();
    for (final item in items) {
      batch.set(_components.doc(item.id), item.toJson());
    }
    await batch.commit();
  }
}
