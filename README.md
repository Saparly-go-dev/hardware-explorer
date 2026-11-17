# 3D Hardware Explorer

Мобильное приложение (Flutter, Android/iOS) для изучения комплектующих ПК:
интерактивные 3D-модели, просмотр в дополненной реальности (AR), характеристики,
проверка совместимости, сравнение и избранное. Данные хранятся в Firebase
(Cloud Firestore + анонимная аутентификация).

## Возможности

| Функция | Где в коде |
|---|---|
| Каталог по категориям, поиск по названию и характеристикам | `lib/screens/catalog_screen.dart` |
| 3D-просмотр: вращение, масштаб, автоповорот | `lib/widgets/hardware_model_view.dart` |
| AR-режим в реальном масштабе (Scene Viewer / WebXR / Quick Look) | `lib/screens/viewer_screen.dart` |
| Характеристики и совместимые комплектующие (сокет, тип памяти) | `lib/screens/detail_screen.dart`, `lib/utils/compatibility.dart` |
| Сравнение до 3 позиций одной категории | `lib/screens/compare_screen.dart` |
| Избранное с синхронизацией в Firestore | `lib/data/favorites_store.dart` |

## Архитектура

```
lib/
├── main.dart                 # запуск, выбор бэкенда (Firebase или офлайн)
├── firebase_options.dart     # создаётся командой flutterfire configure
├── models/hardware_item.dart # модель данных: HardwareItem, Spec, HardwareCategory
├── data/
│   ├── hardware_repository.dart  # Local / Firestore репозитории каталога
│   └── favorites_store.dart      # Local / Firestore хранилище избранного
├── state/app_state.dart      # ChangeNotifier: CatalogState, FavoritesState, CompareState
├── utils/compatibility.dart  # проверка совместимости
├── screens/                  # экраны
└── widgets/                  # переиспользуемые виджеты
assets/
├── data/catalog.json         # исходный каталог (14 позиций, 7 категорий)
└── models/*.glb              # 3D-модели (glTF 2.0)
tools/generate_models.py      # генератор упрощённых 3D-моделей
```

Паттерн: **Repository + Provider (ChangeNotifier)**. Экраны не знают, откуда
приходят данные: если Firebase не настроен или недоступен, приложение
автоматически работает офлайн на локальном каталоге.

## Запуск

```bash
flutter pub get
flutter run            # на подключённом телефоне или эмуляторе
flutter test           # модульные тесты
```

Без настройки Firebase приложение сразу работает в офлайн-режиме
(значок облака с чертой в шапке каталога).

## Подключение Firebase

1. Создайте проект на <https://console.firebase.google.com>.
2. Включите **Authentication → Sign-in method → Anonymous**.
3. Создайте базу **Firestore Database**.
4. Установите инструменты и сгенерируйте конфигурацию:
   ```bash
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   flutterfire configure      # перезапишет lib/firebase_options.dart
   ```
5. Опубликуйте правила безопасности из `firestore.rules`
   (вкладка Rules в консоли или `firebase deploy --only firestore:rules`).

При первом запуске пустая коллекция `components` заполнится данными из
`assets/data/catalog.json`. Дальше каталог можно редактировать прямо в консоли
Firebase — изменения появятся в приложении после обновления списка (свайп вниз).

### О ценах

Поле `price` — ориентировочная цена на старте продаж (MSRP, USD), а не текущая
рыночная: в 2026 году цены, особенно на DDR5, сильно колеблются из-за дефицита памяти.

### Структура данных Firestore

```
components/{id}
  name, brand, category, year, description
  price:    цена на старте продаж, USD
  model:    "assets/models/cpu.glb" или https-ссылка на .glb (Firebase Storage)
  iosModel: (необязательно) https-ссылка на .usdz для AR на iOS
  specs:    [{label: "Сокет", value: "AM5"}, ...]

users/{uid}
  favorites: ["cpu-ryzen7-7800x3d", ...]
  updatedAt: timestamp
```

## 3D-модели и AR

Модели в `assets/models` — стилизованные заглушки, построенные из примитивов
скриптом `python3 tools/generate_models.py`, в реальном масштабе (важно для AR).
Для финальной версии их стоит заменить реалистичными моделями `.glb`
(например, с Sketchfab с лицензией CC), сохранив имена файлов, либо загрузить
их в Firebase Storage и указать ссылку в поле `model`.

Особенности AR:
- **Android**: нужен телефон с поддержкой ARCore (Google Play Services for AR).
  Scene Viewer надёжнее всего работает с моделями по **https-ссылке**,
  поэтому для AR-демонстрации рекомендуется хранить модели в Firebase Storage.
- **iOS**: AR Quick Look требует модель в формате `.usdz` (поле `iosModel`);
  конвертировать `.glb` → `.usdz` можно в Reality Converter от Apple.
- Эмуляторы AR не поддерживают — проверяйте на реальном устройстве.
