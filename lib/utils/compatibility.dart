import '../models/hardware_item.dart';

/// Совместимый компонент и причина совместимости.
class CompatibleItem {
  const CompatibleItem(this.item, this.reason);

  final HardwareItem item;
  final String reason;
}

/// Простая проверка совместимости по ключевым характеристикам:
/// процессор ↔ материнская плата ↔ кулер (сокет), плата/процессор ↔ ОЗУ (тип памяти).
List<CompatibleItem> findCompatible(HardwareItem item, List<HardwareItem> all) {
  final result = <CompatibleItem>[];
  final socket = item.spec('Сокет');
  final memory = item.spec('Тип памяти');
  final coolerSockets = item.spec('Сокеты');

  for (final other in all) {
    if (other.id == item.id || other.category == item.category) continue;

    final otherSocket = other.spec('Сокет');
    final otherMemory = other.spec('Тип памяти');
    final otherCoolerSockets = other.spec('Сокеты');

    if (socket != null && otherSocket != null && socket == otherSocket) {
      result.add(CompatibleItem(other, 'Общий сокет $socket'));
    } else if (socket != null &&
        otherCoolerSockets != null &&
        _splitList(otherCoolerSockets).contains(socket)) {
      result.add(CompatibleItem(other, 'Поддерживает сокет $socket'));
    } else if (coolerSockets != null &&
        otherSocket != null &&
        other.category == HardwareCategory.cpu &&
        _splitList(coolerSockets).contains(otherSocket)) {
      result.add(CompatibleItem(other, 'Подходит для сокета $otherSocket'));
    } else if (memory != null &&
        otherMemory != null &&
        (item.category == HardwareCategory.ram ||
            other.category == HardwareCategory.ram) &&
        _splitList(memory).toSet().intersection(_splitList(otherMemory).toSet()).isNotEmpty) {
      result.add(CompatibleItem(other, 'Поддерживает $otherMemory'));
    }
  }
  return result;
}

List<String> _splitList(String value) =>
    value.split(RegExp(r'[,/]')).map((s) => s.trim()).toList();
