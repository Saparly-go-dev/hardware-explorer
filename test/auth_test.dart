import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/data/favorites_store.dart';
import 'package:hardware_explorer/auth/auth_errors.dart';
import 'package:hardware_explorer/auth/auth_state.dart';
import 'package:hardware_explorer/auth/validators.dart';
import 'package:hardware_explorer/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Валидация форм', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('user'), isNotNull);
      expect(Validators.email('user@mail'), isNotNull);
      expect(Validators.email(' user@mail.com '), isNull);
      expect(Validators.email('a.b+c@sub.domain.kz'), isNull);
    });

    test('пароль: длина, буквы и цифры', () {
      expect(Validators.password(''), isNotNull);
      expect(Validators.password('abc123'), isNotNull); // короткий
      expect(Validators.password('abcdefgh'), isNotNull); // нет цифр
      expect(Validators.password('12345678'), isNotNull); // нет букв
      expect(Validators.password('hardware42'), isNull);
      expect(Validators.password('пароль2026'), isNull);
    });

    test('подтверждение пароля', () {
      final check = Validators.confirmPassword(() => 'hardware42');
      expect(check('hardware42'), isNull);
      expect(check('hardware43'), isNotNull);
    });

    test('имя', () {
      expect(Validators.displayName('  '), isNotNull);
      expect(Validators.displayName('a' * 41), isNotNull);
      expect(Validators.displayName('Сапарлы'), isNull);
    });
  });

  group('Сообщения об ошибках', () {
    String msg(String code) =>
        AuthFailure.from(FirebaseAuthException(code: code)).message;

    test('переводятся на русский', () {
      expect(msg('email-already-in-use'), 'Этот email уже зарегистрирован');
      expect(msg('weak-password'), 'Слишком простой пароль');
      expect(msg('network-request-failed'), 'Нет подключения к интернету');
    });

    test('не раскрывают, существует ли аккаунт', () {
      // Одинаковый текст для «нет пользователя» и «неверный пароль».
      expect(msg('user-not-found'), msg('wrong-password'));
      expect(msg('invalid-credential'), msg('wrong-password'));
    });

    test('неизвестный код не теряется', () {
      expect(msg('some-new-code'), contains('some-new-code'));
    });
  });

  group('Роли и права в офлайн-режиме', () {
    test('без Firebase: сессия есть, облачные функции недоступны', () {
      final auth = AuthState(null);
      expect(auth.initialized, isTrue);
      expect(auth.hasSession, isTrue);
      expect(auth.isGuest, isTrue);
      expect(auth.canSyncFavorites, isFalse);
      expect(auth.canSaveBuilds, isFalse);
      expect(auth.canManageCatalog, isFalse);
    });
  });

  group('Избранное разных пользователей', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('избранное гостя старой версии готово к переносу без повторного выбора', () async {
      SharedPreferences.setMockInitialValues({'favorites_guest1': ['cpu-1']});
      expect(await LocalFavoritesStore('guest1', true).load(), {'cpu-1'});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('favorites_guest1_guest_transfer'), ['cpu-1']);
      expect(prefs.containsKey('favorites_guest2_guest_transfer'), isFalse);
    });

    test('не смешивается при смене аккаунта', () async {
      final fav = FavoritesState(null);

      fav.bindUser('alice', sync: false);
      await fav.load();
      await fav.toggle('cpu-1');
      expect(fav.ids, {'cpu-1'});

      fav.bindUser('bob', sync: false);
      await fav.load();
      expect(fav.ids, isEmpty);

      fav.bindUser('alice', sync: false);
      await fav.load();
      expect(fav.ids, {'cpu-1'});
    });
  });
}
