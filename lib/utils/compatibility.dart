import '../models/hardware_item.dart';

/// Совместимый компонент и причина совместимости.
class CompatibleItem {
  const CompatibleItem(this.item, this.reason);

  final HardwareItem item;
  final String reason;
}

/// Проверка одного габарита. null означает, что для пары это правило неприменимо.
({bool? fits, String reason})? checkClearance(HardwareItem a, HardwareItem b) {
  final enclosure = a.category == HardwareCategory.pcCase ? a : b;
  if (enclosure.category != HardwareCategory.pcCase) return null;
  final part = identical(enclosure, a) ? b : a;
  final gpu = part.category == HardwareCategory.gpu;
  if (!gpu &&
      !(part.category == HardwareCategory.cooling &&
          (part.spec('Тип') ?? '').toLowerCase().contains('башенн'))) {
    return null;
  }
  num? read(HardwareItem item, String key) =>
      item.specs.where((s) => s.key == key).firstOrNull?.millimeters;
  final size = read(part, gpu ? 'gpuLength' : 'coolerHeight');
  final limit = read(enclosure, gpu ? 'maxGpuLength' : 'maxCoolerHeight');
  final axis = gpu ? 'Длина видеокарты' : 'Высота кулера';
  if (size == null || limit == null || size <= 0 || limit <= 0) {
    return (fits: null, reason: '$axis · Недостаточно данных');
  }
  return (
    fits: size <= limit,
    reason:
        '$axis $size мм · предел $limit мм · '
        '${size <= limit ? "помещается" : "превышение"}',
  );
}

/// Проверка сокета, поколения памяти или форм-фактора. У каждой пары категорий
/// есть конкретные поля, сравниваемые независимо от порядка выбора деталей.
({bool? fits, String reason})? checkInterface(
  HardwareItem first,
  HardwareItem second,
) {
  if (first.category == second.category) return null;
  final parts = {first.category: first, second.category: second};
  final cpu = parts[HardwareCategory.cpu];
  final board = parts[HardwareCategory.motherboard];
  final cooler = parts[HardwareCategory.cooling];
  final ram = parts[HardwareCategory.ram];
  final enclosure = parts[HardwareCategory.pcCase];

  ({bool? fits, String reason}) compare(
    String label,
    String? left,
    String? right,
  ) {
    Set<String> options(String? value) => (value ?? '')
        .split(RegExp(r'[,/]'))
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    final a = options(left);
    final b = options(right);
    if (a.isEmpty || b.isEmpty) {
      return (fits: null, reason: '$label · Недостаточно данных');
    }
    final shared = a.intersection(b);
    return shared.isEmpty
        ? (fits: false, reason: '$label · $left и $right не совпадают')
        : (fits: true, reason: '$label · совпадает ${shared.join(", ")}');
  }

  if (cpu != null && board != null) {
    return compare('Сокет', cpu.spec('Сокет'), board.spec('Сокет'));
  }
  if (cpu != null && cooler != null) {
    return compare('Сокет', cpu.spec('Сокет'), cooler.spec('Сокеты'));
  }
  final memoryHost = board ?? cpu;
  if (ram != null && memoryHost != null) {
    return compare(
      'Тип памяти',
      ram.spec('Тип памяти'),
      memoryHost.spec('Тип памяти'),
    );
  }
  if (board != null && enclosure != null) {
    return compare(
      'Форм-фактор',
      board.spec('Форм-фактор'),
      enclosure.spec('Форм-факторы плат'),
    );
  }
  return null;
}

List<CompatibleItem> findCompatible(
  HardwareItem item,
  List<HardwareItem> all,
) => [
  for (final other in all)
    if (checkInterface(item, other) case (fits: true, reason: final reason))
      CompatibleItem(other, reason),
];
