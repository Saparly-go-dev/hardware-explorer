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
/// Облачные данные (цены, описания) имеют приоритет, но 3D-модели
/// поставляются вместе с приложением, поэтому:
///  • путь к встроенной модели (`assets/...`) берётся из текущей версии приложения;
///  • позиции, которых ещё нет в облаке, добавляются из встроенного каталога —
///    администратор выгружает их кнопкой «Обновить каталог в облаке».
/// Если коллекция пуста, при первом запуске она заполняется встроенными данными.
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
    final bundled = await fallback.fetchAll();
    try {
      var snapshot = await _components.get();
      if (snapshot.docs.isEmpty) {
        await _write(bundled);
        snapshot = await _components.get();
      }
      return merge(
        cloud: [
          for (final d in snapshot.docs) _parse(d.id, d.data()),
        ].whereType<HardwareItem>().toList(),
        bundled: bundled,
      );
    } on FirebaseException catch (e) {
      // Нет прав на запись (пользователь не вошёл) или нет сети без кэша —
      // показываем локальный каталог, чтобы приложение оставалось рабочим.
      debugPrint('Firestore: ${e.code}, используется локальный каталог');
      return bundled;
    }
  }

  /// Объединение облачного и встроенного каталогов (см. описание класса).
  @visibleForTesting
  static List<HardwareItem> merge({
    required List<HardwareItem> cloud,
    required List<HardwareItem> bundled,
  }) {
    final local = {for (final i in bundled) i.id: i};
    final result = <HardwareItem>[];
    for (final item in cloud) {
      final own = local.remove(item.id);
      result.add(own != null && item.model.startsWith('assets/')
          ? item.withModel(own.model)
          : item);
    }
    return result..addAll(local.values);
  }

  /// Выгружает встроенный каталог в Firestore (только для администратора —
  /// проверяется правилами безопасности). Возвращает число записей.
  Future<int> uploadBundledCatalog() async {
    final items = await fallback.fetchAll();
    await _write(items);
    return items.length;
  }

  Future<void> _write(List<HardwareItem> items) async {
    final batch = _db.batch();
    for (final item in items) {
      batch.set(_components.doc(item.id), item.toJson());
    }
    await batch.commit();
  }

  /// Документ с неизвестной категорией (например, добавленный более новой
  /// версией приложения) пропускается, а не ломает весь каталог.
  HardwareItem? _parse(String id, Map<String, dynamic> data) {
    try {
      return HardwareItem.fromJson(data, id: id);
    } catch (e) {
      debugPrint('Пропущен компонент $id: $e');
      return null;
    }
  }
}
