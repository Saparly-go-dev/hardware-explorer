import 'package:flutter/material.dart';

import '../models/hardware_item.dart';

class ComponentEditor extends StatefulWidget {
  const ComponentEditor({
    super.key,
    this.item,
    required this.ids,
    required this.assets,
  });
  final HardwareItem? item;
  final Set<String> ids;
  final Set<String> assets;

  @override
  State<ComponentEditor> createState() => _ComponentEditorState();
}

class _ComponentEditorState extends State<ComponentEditor> {
  final form = GlobalKey<FormState>();
  final fields = <String, String>{};
  late HardwareCategory category;
  late bool archived;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    category = i?.category ?? HardwareCategory.cpu;
    archived = i?.archived ?? false;
    fields.addAll({
      'id': i?.id ?? '',
      'name': i?.name ?? '',
      'brand': i?.brand ?? '',
      'year': i?.year.toString() ?? '',
      'price': i?.price.toString() ?? '',
      'model': i?.model ?? '',
      'iosModel': i?.iosModel ?? '',
      'arModel': i?.arModel ?? '',
      'description': i?.description ?? '',
      'specs': i?.specs.map((s) => '${s.label} = ${s.value}').join('\n') ?? '',
    });
  }

  bool https(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
  }

  List<Spec> parseSpecs(String value) {
    final specs = <Spec>[];
    for (final line in value.split('\n').where((l) => l.trim().isNotEmpty)) {
      final sep = line.indexOf('=');
      if (sep < 1 || sep == line.length - 1) throw const FormatException();
      final spec = Spec(
        line.substring(0, sep).trim(),
        line.substring(sep + 1).trim(),
      );
      if (spec.label.isEmpty ||
          spec.value.isEmpty ||
          specs.any((s) => s.key == spec.key)) {
        throw const FormatException();
      }
      if (Spec.dimensionLabels.containsKey(spec.key) &&
          !(spec.key == 'coolerHeight' && spec.value.contains('радиатор')) &&
          (spec.millimeters ?? 0) <= 0) {
        throw const FormatException();
      }
      specs.add(spec);
    }
    return specs;
  }

  String? validate(String key, String value) {
    switch (key) {
      case 'id':
        if (widget.item == null &&
            (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,99}$').hasMatch(value) ||
                widget.ids.contains(value))) {
          return 'Нужен уникальный ID: a–z, цифры, дефис или подчёркивание';
        }
      case 'name':
        if (value.isEmpty || value.length > 100) {
          return 'Введите от 1 до 100 символов';
        }
      case 'price':
        final n = num.tryParse(value);
        if (n == null || !n.isFinite || n < 0) return 'Введите цену от 0 в USD';
      case 'year':
        if ((int.tryParse(value) ?? 0) < 1970) return 'Введите год от 1970';
      case 'model':
        if (!widget.assets.contains(value) && !https(value)) {
          return 'Нужен путь к встроенной модели или HTTPS-ссылка';
        }
      case 'arModel' || 'iosModel':
        if (value.isNotEmpty && !https(value)) return 'Введите HTTPS-ссылку';
      case 'specs':
        try {
          parseSpecs(value);
        } on FormatException {
          return 'Проверьте имена, значения и размеры в мм или см';
        }
      default:
        if (value.isEmpty) return 'Заполните поле';
    }
    return null;
  }

  Widget field(String key, String label, {int lines = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      initialValue: fields[key],
      readOnly: key == 'id' && widget.item != null,
      minLines: lines,
      maxLines: lines > 1 ? null : 1,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => fields[key] = v.trim(),
      validator: (v) => validate(key, (v ?? '').trim()),
    ),
  );

  void submit() {
    if (!form.currentState!.validate()) return;
    final item = HardwareItem(
      id: fields['id']!,
      name: fields['name']!,
      brand: fields['brand']!,
      category: category,
      price: num.parse(fields['price']!),
      year: int.parse(fields['year']!),
      model: fields['model']!,
      description: fields['description']!,
      specs: parseSpecs(fields['specs']!),
      arModel: fields['arModel']!.isEmpty ? null : fields['arModel'],
      iosModel: fields['iosModel']!.isEmpty ? null : fields['iosModel'],
      archived: archived,
    );
    Navigator.pop(context, item);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.item == null ? 'Новый компонент' : 'Редактирование'),
    ),
    body: Form(
      key: form,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field('id', 'Идентификатор'),
            field('name', 'Модель'),
            field('brand', 'Производитель'),
            DropdownButtonFormField(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Категория'),
              items: [
                for (final c in HardwareCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.title)),
              ],
              onChanged: (v) => setState(() => category = v!),
            ),
            const SizedBox(height: 16),
            field('year', 'Год выпуска'),
            field('price', 'Стартовая цена, USD'),
            field('description', 'Описание', lines: 2),
            field('model', '3D-модель'),
            field('arModel', 'AR-ссылка GLB (необязательно)'),
            field('iosModel', 'AR-ссылка USDZ (необязательно)'),
            field(
              'specs',
              'Характеристики · по строке «имя = значение»',
              lines: 3,
            ),
            SwitchListTile(
              title: const Text('В архиве'),
              subtitle: const Text('Скрыть из каталога'),
              value: archived,
              onChanged: (v) => setState(() => archived = v),
            ),
            FilledButton(onPressed: submit, child: const Text('Сохранить')),
          ],
        ),
      ),
    ),
  );
}
