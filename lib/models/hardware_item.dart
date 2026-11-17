import 'package:flutter/material.dart';

/// Категория комплектующего ПК.
enum HardwareCategory {
  cpu('Процессоры', Icons.memory),
  gpu('Видеокарты', Icons.videogame_asset),
  ram('Оперативная память', Icons.view_week),
  storage('Накопители', Icons.storage),
  motherboard('Материнские платы', Icons.developer_board),
  psu('Блоки питания', Icons.power),
  cooling('Охлаждение', Icons.ac_unit);

  const HardwareCategory(this.title, this.icon);

  final String title;
  final IconData icon;

  static HardwareCategory fromId(String id) =>
      HardwareCategory.values.firstWhere((c) => c.name == id,
          orElse: () => throw FormatException('Неизвестная категория: $id'));
}

/// Одна характеристика: «Сокет» → «AM5».
class Spec {
  const Spec(this.label, this.value);

  final String label;
  final String value;

  factory Spec.fromJson(Map<String, dynamic> json) =>
      Spec(json['label'] as String, json['value'] as String);

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
}

/// Комплектующее ПК с 3D-моделью и характеристиками.
class HardwareItem {
  const HardwareItem({
    required this.id,
    required this.name,
    required this.brand,
    required this.category,
    required this.price,
    required this.year,
    required this.model,
    required this.description,
    required this.specs,
    this.iosModel,
  });

  final String id;
  final String name;
  final String brand;
  final HardwareCategory category;

  /// Ориентировочная цена на старте продаж (MSRP), USD.
  final num price;
  final int year;

  /// Путь к .glb: `assets/models/...` или https-ссылка (Firebase Storage).
  final String model;

  /// Необязательная .usdz-модель для AR Quick Look на iOS.
  final String? iosModel;
  final String description;
  final List<Spec> specs;

  String get fullName => '$brand $name';

  String? spec(String label) {
    for (final s in specs) {
      if (s.label == label) return s.value;
    }
    return null;
  }

  factory HardwareItem.fromJson(Map<String, dynamic> json, {String? id}) =>
      HardwareItem(
        id: id ?? json['id'] as String,
        name: json['name'] as String,
        brand: json['brand'] as String,
        category: HardwareCategory.fromId(json['category'] as String),
        price: json['price'] as num,
        year: (json['year'] as num).toInt(),
        model: json['model'] as String,
        iosModel: json['iosModel'] as String?,
        description: json['description'] as String,
        specs: (json['specs'] as List)
            .map((e) => Spec.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'brand': brand,
        'category': category.name,
        'price': price,
        'year': year,
        'model': model,
        if (iosModel != null) 'iosModel': iosModel,
        'description': description,
        'specs': specs.map((s) => s.toJson()).toList(),
      };
}
