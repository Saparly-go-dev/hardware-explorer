import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Хранилище идентификаторов избранных комплектующих.
abstract class FavoritesStore {
  Future<Set<String>> load();
  Future<void> save(Set<String> ids);
}

/// Избранное на устройстве (SharedPreferences).
class LocalFavoritesStore implements FavoritesStore {
  static const _key = 'favorites';

  @override
  Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_key) ?? const []).toSet();
  }

  @override
  Future<void> save(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, ids.toList());
  }
}

/// Избранное в Firestore: документ `users/{uid}` с полем `favorites`.
/// Локальная копия сохраняется всегда — приложение работает и офлайн.
class FirestoreFavoritesStore implements FavoritesStore {
  FirestoreFavoritesStore(this._db, this._uid);

  final FirebaseFirestore _db;
  final String _uid;
  final _local = LocalFavoritesStore();

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection('users').doc(_uid);

  @override
  Future<Set<String>> load() async {
    final local = await _local.load();
    try {
      final snap = await _doc.get();
      final remote = ((snap.data()?['favorites'] as List?) ?? const [])
          .cast<String>()
          .toSet();
      final merged = {...local, ...remote};
      await _local.save(merged);
      return merged;
    } catch (_) {
      return local;
    }
  }

  @override
  Future<void> save(Set<String> ids) async {
    await _local.save(ids);
    try {
      await _doc.set({
        'favorites': ids.toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Нет сети — синхронизируется Firestore автоматически позже.
    }
  }
}
