import 'package:cloud_firestore/cloud_firestore.dart';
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
          return byCategory != 0
              ? byCategory
              : a.fullName.compareTo(b.fullName);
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

/// Избранное текущего пользователя.
///
/// При смене пользователя ([bindUser]) переключается хранилище:
/// вошедший в Firebase — облако + копия на устройстве, иначе — только устройство.
class FavoritesState extends ChangeNotifier {
  FavoritesState(this._db);

  final FirebaseFirestore? _db;
  FavoritesStore _store = LocalFavoritesStore();
  String? _boundUid;
  bool _bound = false;
  bool _sync = false;
  Set<String> _ids = {};
  Future<void> _initialLoad = Future.value();

  /// Увеличивается при каждом изменении: устаревшая загрузка,
  /// завершившаяся позже, не затрёт свежие данные.
  int _version = 0;

  Set<String> get ids => _ids;
  bool contains(String id) => _ids.contains(id);

  void bindUser(String? uid, {required bool sync}) {
    if (_bound && uid == _boundUid && sync == _sync) return;
    _sync = sync;
    _bound = true;
    _boundUid = uid;
    _store = (sync && uid != null && _db != null)
        ? FirestoreFavoritesStore(_db, uid)
        : LocalFavoritesStore(uid, uid != null && !sync);
    _version++;
    _ids = {};
    notifyListeners();
    _initialLoad = load();
  }

  Future<void> load() async {
    final store = _store;
    final version = _version;
    final ids = await store.load();
    // Пользователь сменился или избранное изменили во время загрузки.
    if (!identical(store, _store) || version != _version) return;
    _ids = ids;
    notifyListeners();
  }

  Future<void> toggle(String id) async {
    final store = _store;
    await _initialLoad;
    if (!identical(store, _store)) return;
    _version++;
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

  void refreshFrom(CatalogState catalog) {
    if (catalog.loading || catalog.error != null || _items.isEmpty) return;
    final current = _items
        .map((i) => catalog.byId(i.id))
        .whereType<HardwareItem>()
        .toList();
    final next = current
        .where((i) => i.category == current.first.category)
        .toList();
    if (listEquals(next, _items)) return;
    _items
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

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
