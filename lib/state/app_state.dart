import 'package:flutter/foundation.dart';

import '../data/favorites_store.dart';
import '../data/hardware_repository.dart';
import '../models/hardware_item.dart';

/// Состояние каталога: загрузка, поиск и фильтрация.
class CatalogState extends ChangeNotifier {
  CatalogState(this.repository);

  final HardwareRepository repository;

  List<HardwareItem> _items = const [];
  bool _loading = false;
  String? _error;

  List<HardwareItem> get items => _items;
  bool get loading => _loading;
  String? get error => _error;

  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      // Одинаковый порядок для любого источника: по категории, затем по названию.
      _items = (await repository.fetchAll())
        ..sort((a, b) {
          final byCategory = a.category.index.compareTo(b.category.index);
          return byCategory != 0 ? byCategory : a.fullName.compareTo(b.fullName);
        });
    } catch (e) {
      _error = 'Не удалось загрузить каталог: $e';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  HardwareItem? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<HardwareItem> search({String query = '', HardwareCategory? category}) {
    final q = query.trim().toLowerCase();
    return _items.where((i) {
      if (category != null && i.category != category) return false;
      if (q.isEmpty) return true;
      return i.fullName.toLowerCase().contains(q) ||
          i.specs.any((s) => s.value.toLowerCase().contains(q));
    }).toList();
  }
}

/// Избранное пользователя.
class FavoritesState extends ChangeNotifier {
  FavoritesState(this._store);

  final FavoritesStore _store;
  Set<String> _ids = {};

  Set<String> get ids => _ids;
  bool contains(String id) => _ids.contains(id);

  Future<void> load() async {
    _ids = await _store.load();
    notifyListeners();
  }

  Future<void> toggle(String id) async {
    _ids = {..._ids};
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
    await _store.save(_ids);
  }
}

/// Список комплектующих для сравнения (до [maxItems] штук одной категории).
class CompareState extends ChangeNotifier {
  static const maxItems = 3;

  final List<HardwareItem> _items = [];

  List<HardwareItem> get items => List.unmodifiable(_items);
  bool contains(HardwareItem item) => _items.any((i) => i.id == item.id);

  /// Возвращает текст ошибки или null, если всё успешно.
  String? toggle(HardwareItem item) {
    if (contains(item)) {
      _items.removeWhere((i) => i.id == item.id);
      notifyListeners();
      return null;
    }
    if (_items.isNotEmpty && _items.first.category != item.category) {
      return 'Сравнивать можно только комплектующие одной категории '
          '(«${_items.first.category.title}»)';
    }
    if (_items.length >= maxItems) {
      return 'Можно сравнить не более $maxItems позиций';
    }
    _items.add(item);
    notifyListeners();
    return null;
  }

  void clear() {
    _items.clear();
    notifyListeners();
  }
}
