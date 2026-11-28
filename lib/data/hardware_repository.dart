import 'dart:convert';

import 'package:collection/collection.dart';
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
/// Опустевшая коллекция читается как встроенный каталог.
class FirestoreHardwareRepository implements HardwareRepository {
  FirestoreHardwareRepository(
    this._db, {
    this.fallback = const LocalHardwareRepository(),
  });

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
      final snapshot = await _components.get();
      return merge(
        cloud: [for (final d in snapshot.docs) _parse(d.id, d.data())]
            .whereType<HardwareItem>()
            .toList(),
        bundled: bundled,
      );
    } on FirebaseException catch (e) {
      // При ошибке чтения по-прежнему доступен встроенный каталог.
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
      if (item.archived) continue;
      if (own == null) {
        result.add(item);
      } else {
        final obsoleteAsset = item.model.startsWith('assets/') &&
            item.model != own.model && !bundled.any((b) => b.model == item.model);
        result.add(item.withModel(obsoleteAsset ? own.model : item.model,
            bundledModel: own.model));
      }
    }
    return result..addAll(local.values);
  }

  Future<Map<String, Map<String, dynamic>>> adminSnapshot() async {
    final snapshot = await _components.get(
      const GetOptions(source: Source.server),
    );
    return {for (final d in snapshot.docs) d.id: d.data()};
  }

  /// Сравниваем снимок формы с актуальными документами до первой записи.
  /// Это защищает и от правок, сделанных напрямую в консоли.
  Future<void> publish(
    Map<String, HardwareItem> changes,
    Map<String, Map<String, dynamic>> originals,
  ) async {
    if (changes.isEmpty) return;
    await _db.runTransaction((tx) async {
      for (final id in changes.keys) {
        final current = await tx.get(_components.doc(id));
        if (!const DeepCollectionEquality().equals(
          current.data(),
          originals[id],
        )) {
          throw StateError(
            'Запись $id изменилась. Обновите список и повторите.',
          );
        }
      }
      for (final item in changes.values) {
        tx.set(_components.doc(item.id), {
          ...item.toJson(),
          'archived': item.archived,
          if (item.arModel == null) 'arModel': FieldValue.delete(),
          if (item.iosModel == null) 'iosModel': FieldValue.delete(),
        }, SetOptions(merge: true));
      }
    });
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
