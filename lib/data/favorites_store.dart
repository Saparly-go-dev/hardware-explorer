import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Хранилище идентификаторов избранных комплектующих.
abstract class FavoritesStore {
  Future<Set<String>> load();
  Future<void> save(Set<String> ids);
}

/// Избранное на устройстве (SharedPreferences).
/// У каждого пользователя свой ключ, чтобы на общем устройстве
/// избранное разных аккаунтов не смешивалось.
class LocalFavoritesStore implements FavoritesStore {
  LocalFavoritesStore([String? uid, this.guest = false])
    : _key = uid == null ? 'favorites' : 'favorites_$uid';

  final String _key;
  final bool guest;

  @override
  Future<Set<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_key) ?? const <String>[];
    // В прежней версии гостевой кэш мог существовать до появления метки переноса.
    if (guest &&
        ids.isNotEmpty &&
        !prefs.containsKey('${_key}_guest_transfer')) {
      await prefs.setStringList('${_key}_guest_transfer', ids);
    }
    return ids.toSet();
  }

  @override
  Future<void> save(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, ids.toList());
    if (guest) {
      await prefs.setStringList('${_key}_guest_transfer', ids.toList());
    }
  }
}

/// Избранное в Firestore: документ `users/{uid}` с полем `favorites`.
/// Локальная копия сохраняется всегда — приложение работает и офлайн.
class FirestoreFavoritesStore implements FavoritesStore {
  FirestoreFavoritesStore(this._db, this._uid)
    : _local = LocalFavoritesStore(_uid);

  final FirebaseFirestore _db;
  final String _uid;
  final LocalFavoritesStore _local;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.collection('users').doc(_uid);

  @override
  Future<Set<String>> load() async {
    final local = await _local.load();
    try {
      final prefs = await SharedPreferences.getInstance();
      final transferKey = 'favorites_${_uid}_guest_transfer';
      final transfer = prefs.getStringList(transferKey);
      if (transfer != null) {
        if (transfer.isNotEmpty) {
          await _doc
              .set({
                'favorites': FieldValue.arrayUnion(transfer),
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true))
              .timeout(const Duration(seconds: 8));
        }
        await prefs.remove(transferKey);
      }
      final snap = await _doc.get();
      final remote = ((snap.data()?['favorites'] as List?) ?? const [])
          .cast<String>()
          .toSet();
      await _local.save(remote);
      return remote;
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
      // Нет сети — Firestore синхронизирует изменения позже.
    }
  }
}
