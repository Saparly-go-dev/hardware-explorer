import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Ошибка входа/регистрации с понятным пользователю текстом.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;

  /// Преобразует исключение Firebase/Google в сообщение на русском.
  factory AuthFailure.from(Object error) {
    if (error is AuthFailure) return error;
    if (error is FirebaseAuthException) {
      return AuthFailure(_firebaseMessage(error.code), code: error.code);
    }
    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        return const AuthFailure('Вход через Google отменён', code: 'canceled');
      }
      return AuthFailure('Не удалось войти через Google: ${error.description ?? error.code.name}',
          code: error.code.name);
    }
    return AuthFailure('Неизвестная ошибка: $error');
  }

  static String _firebaseMessage(String code) => switch (code) {
        'invalid-email' => 'Некорректный адрес электронной почты',
        'user-disabled' => 'Аккаунт заблокирован',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'Неверный email или пароль',
        'email-already-in-use' => 'Этот email уже зарегистрирован',
        'credential-already-in-use' => 'Этот аккаунт уже привязан к другому пользователю',
        'weak-password' => 'Слишком простой пароль',
        'too-many-requests' => 'Слишком много попыток. Попробуйте позже',
        'network-request-failed' => 'Нет подключения к интернету',
        'operation-not-allowed' =>
          'Этот способ входа не включён в консоли Firebase',
        'requires-recent-login' =>
          'Для этого действия войдите в аккаунт заново',
        'provider-already-linked' => 'Этот способ входа уже привязан',
        _ => 'Ошибка авторизации ($code)',
      };
}
