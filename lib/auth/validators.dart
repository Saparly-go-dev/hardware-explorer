/// Проверка полей форм входа и регистрации.
/// Возвращают текст ошибки или null, если значение корректно
/// (формат, который ожидает `TextFormField.validator`).
class Validators {
  static final _emailRegExp = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

  static const minPasswordLength = 8;

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Введите email';
    if (!_emailRegExp.hasMatch(v)) return 'Некорректный email';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Введите пароль';
    if (v.length < minPasswordLength) {
      return 'Минимум $minPasswordLength символов';
    }
    if (!RegExp(r'[A-Za-zА-Яа-я]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Пароль должен содержать буквы и цифры';
    }
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) =>
      (value) => value == original() ? null : 'Пароли не совпадают';

  static String? displayName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Введите имя';
    if (v.length > 40) return 'Не более 40 символов';
    return null;
  }
}
