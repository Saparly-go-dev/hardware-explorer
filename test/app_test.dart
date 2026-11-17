import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/data/hardware_repository.dart';
import 'package:hardware_explorer/models/hardware_item.dart';
import 'package:hardware_explorer/state/app_state.dart';
import 'package:hardware_explorer/utils/compatibility.dart';

List<HardwareItem> loadCatalog() {
  final raw = File('assets/data/catalog.json').readAsStringSync();
  return (jsonDecode(raw) as List)
      .map((e) => HardwareItem.fromJson(e as Map<String, dynamic>))
      .toList();
}

void main() {
  final catalog = loadCatalog();
  HardwareItem byId(String id) => catalog.firstWhere((i) => i.id == id);

  group('Каталог', () {
    test('парсится и содержит все категории', () {
      expect(catalog, isNotEmpty);
      expect(catalog.map((i) => i.category).toSet(),
          HardwareCategory.values.toSet());
    });

    test('идентификаторы уникальны, 3D-модели существуют', () {
      expect(catalog.map((i) => i.id).toSet().length, catalog.length);
      for (final item in catalog) {
        expect(File(item.model).existsSync(), isTrue, reason: item.model);
      }
    });

    test('toJson / fromJson сохраняет данные', () {
      final item = catalog.first;
      final copy = HardwareItem.fromJson(item.toJson());
      expect(copy.toJson(), item.toJson());
    });
  });

  group('Совместимость', () {
    test('Ryzen 7800X3D совместим с платой AM5, DDR5 и кулерами', () {
      final names = findCompatible(byId('cpu-ryzen7-7800x3d'), catalog)
          .map((c) => c.item.id)
          .toSet();
      expect(names, contains('mb-asus-rog-strix-b650-a'));
      expect(names, isNot(contains('mb-msi-mag-z790-tomahawk')));
      expect(names, contains('ram-kingston-fury-beast-ddr5'));
      expect(names, contains('cool-noctua-nh-d15'));
    });
  });

  group('Сравнение', () {
    test('не допускает разные категории и больше 3 позиций', () {
      final state = CompareState();
      expect(state.toggle(byId('cpu-ryzen7-7800x3d')), isNull);
      expect(state.toggle(byId('gpu-rx-7800-xt')), isNotNull);
      expect(state.toggle(byId('cpu-core-i5-14600k')), isNull);
      expect(state.items.length, 2);
      // повторное нажатие убирает из сравнения
      expect(state.toggle(byId('cpu-core-i5-14600k')), isNull);
      expect(state.items.length, 1);
    });
  });

  group('Поиск', () {
    test('ищет по названию и по характеристикам', () {
      final state = CatalogState(_FakeRepo(catalog));
      return state.load().then((_) {
        expect(state.search(query: 'ryzen').length, 1);
        expect(state.search(query: 'AM5').length, greaterThanOrEqualTo(3));
        expect(state.search(category: HardwareCategory.gpu).length, 2);
      });
    });
  });
}

class _FakeRepo implements HardwareRepository {
  _FakeRepo(this.items);
  final List<HardwareItem> items;
  @override
  String get sourceName => 'test';
  @override
  Future<List<HardwareItem>> fetchAll() async => items;
}
