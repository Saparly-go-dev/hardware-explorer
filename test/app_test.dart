import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

  group('3D-модели', () {
    test('у каждого товара своя модель', () {
      expect(catalog.map((i) => i.model).toSet().length, catalog.length);
    });

    test('модели — корректные GLB (glTF 2.0)', () {
      for (final item in catalog) {
        final bytes = File(item.model).readAsBytesSync();
        final header = ByteData.sublistView(bytes, 0, 12);
        expect(header.getUint32(0, Endian.little), 0x46546C67, reason: item.model); // "glTF"
        expect(header.getUint32(4, Endian.little), 2);
        expect(header.getUint32(8, Endian.little), bytes.length);
      }
    });
  });

  group('Объединение облачного и встроенного каталогов', () {
    test('облачные данные важнее, модель и новые позиции — из приложения', () {
      final cpu = byId('cpu-ryzen7-7800x3d');
      final cloudCpu = HardwareItem.fromJson(
          {...cpu.toJson(), 'price': 399, 'model': 'assets/models/cpu.glb'});
      final merged = FirestoreHardwareRepository.merge(
          cloud: [cloudCpu], bundled: catalog);

      final m = merged.firstWhere((i) => i.id == cpu.id);
      expect(m.price, 399); // цена из облака
      expect(m.model, cpu.model); // модель из текущей версии приложения
      expect(merged.length, catalog.length); // новые позиции добавлены
    });

    test('внешняя ссылка на модель из облака сохраняется', () {
      final cpu = byId('cpu-ryzen7-7800x3d');
      const url = 'https://example.com/cpu.glb';
      final merged = FirestoreHardwareRepository.merge(
          cloud: [HardwareItem.fromJson({...cpu.toJson(), 'model': url})],
          bundled: catalog);
      expect(merged.firstWhere((i) => i.id == cpu.id).model, url);
    });
  });

  group('Совместимость', () {
    test('корпус ↔ материнская плата по форм-фактору', () {
      final board = byId('mb-asus-rog-strix-b650-a');
      final pcCase = byId('case-nzxt-h5-flow');
      expect(pcCase.category, HardwareCategory.pcCase);
      expect(pcCase.toJson()['category'], 'case');
      expect(findCompatible(board, catalog).map((c) => c.item.id), contains(pcCase.id));
      expect(findCompatible(pcCase, catalog).map((c) => c.item.id), contains(board.id));
      // блок питания тоже ATX, но к корпусу по этому правилу не относится
      expect(findCompatible(pcCase, catalog).map((c) => c.item.category),
          everyElement(HardwareCategory.motherboard));
    });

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
        expect(state.search(query: 'ryzen').length, 2);
        expect(state.search(query: '7800X3D').length, 1);
        expect(state.search(query: 'AM5').length, greaterThanOrEqualTo(3));
        expect(state.search(category: HardwareCategory.gpu).length, 3);
        expect(state.search(category: HardwareCategory.pcCase).length, 2);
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
