import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_errors.dart';

/// Роль пользователя — основа авторизации (что ему разрешено).
enum UserRole {
  /// Анонимный гость: только просмотр, избранное на устройстве.
  guest('Гость'),

  /// Зарегистрированный пользователь: облачное избранное, сборки.
  user('Пользователь'),

  /// Администратор: управление каталогом.
  admin('Администратор');

  const UserRole(this.title);
  final String title;
}

/// Web Client ID (OAuth client type 3) из google-services.json.
/// Нужен Android для входа через Google; появляется после включения
/// провайдера Google в консоли Firebase.
const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// Обёртка над Firebase Authentication: все способы входа в одном месте.
class AuthService {
  AuthService(this._auth, this._db);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  bool _googleInitialized = false;

  User? get currentUser => _auth.currentUser;

  /// Срабатывает при входе/выходе и при изменении профиля (имя, email).
  Stream<User?> userChanges() => _auth.userChanges();

  /// Роль: администратор — если есть документ `admins/{uid}`
  /// (создаётся только вручную в консоли Firebase).
  Future<UserRole> loadRole(User user) async {
    if (user.isAnonymous) return UserRole.guest;
    try {
      final doc = await _db.collection('admins').doc(user.uid).get();
      return doc.exists ? UserRole.admin : UserRole.user;
    } catch (_) {
      return UserRole.user;
    }
  }

  Future<void> signInAsGuest() => _guard(() => _auth.signInAnonymously());

  Future<void> signInWithEmail(String email, String password) => _guard(() =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  /// Регистрация. Если пользователь был гостем — анонимный аккаунт
  /// превращается в постоянный (UID и избранное сохраняются).
  Future<void> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) =>
      _guard(() async {
        final credential =
            EmailAuthProvider.credential(email: email.trim(), password: password);
        final current = _auth.currentUser;
        final result = current != null && current.isAnonymous
            ? await current.linkWithCredential(credential)
            : await _auth.createUserWithEmailAndPassword(
                email: email.trim(), password: password);
        final user = result.user!;
        await user.updateDisplayName(name.trim());
        await user.sendEmailVerification();
        await user.reload();
      });

  Future<void> signInWithGoogle() => _guard(() async {
        final google = GoogleSignIn.instance;
        if (!_googleInitialized) {
          await google.initialize(
              serverClientId:
                  googleServerClientId.isEmpty ? null : googleServerClientId);
          _googleInitialized = true;
        }
        final account = await google.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) {
          throw const AuthFailure('Google не вернул токен входа');
        }
        final credential = GoogleAuthProvider.credential(idToken: idToken);

        final current = _auth.currentUser;
        if (current != null && current.isAnonymous) {
          try {
            await current.linkWithCredential(credential);
            return;
          } on FirebaseAuthException catch (e) {
            // Google-аккаунт уже зарегистрирован — просто входим в него.
            if (e.code != 'credential-already-in-use') rethrow;
          }
        }
        await _auth.signInWithCredential(credential);
      });

  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> sendEmailVerification() =>
      _guard(() async => _auth.currentUser?.sendEmailVerification());

  /// Обновляет данные пользователя (например, после подтверждения email).
  Future<void> reloadUser() => _guard(() async => _auth.currentUser?.reload());

  Future<void> updateDisplayName(String name) =>
      _guard(() async => _auth.currentUser?.updateDisplayName(name.trim()));

  Future<void> signOut() => _guard(() async {
        if (_googleInitialized) await GoogleSignIn.instance.signOut();
        await _auth.signOut();
      });

  /// Удаление аккаунта вместе с данными пользователя
  /// (обязательное требование App Store и Google Play).
  Future<void> deleteAccount() => _guard(() async {
        final user = _auth.currentUser;
        if (user == null) return;
        await _db.collection('users').doc(user.uid).delete();
        await user.delete();
        if (_googleInitialized) await GoogleSignIn.instance.signOut();
      });

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      throw AuthFailure.from(e);
    }
  }
}
