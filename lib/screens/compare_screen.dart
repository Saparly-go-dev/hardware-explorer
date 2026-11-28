import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hardware_item.dart';
import '../state/app_state.dart';
import 'detail_screen.dart';

/// Таблица сравнения характеристик (до 3 комплектующих одной категории).
class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  bool differences = false;
  @override
  Widget build(BuildContext context) {
    final compare = context.watch<CompareState>();
    final items = compare.items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Сравнение'),
        bottom: items.length < 2
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: SwitchListTile(
                  title: const Text('Только различия'),
                  value: differences,
                  onChanged: (v) => setState(() => differences = v),
                ),
              ),
        actions: [
          if (items.isNotEmpty)
            IconButton(
              tooltip: 'Очистить',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: compare.clear,
            ),
        ],
      ),
      body: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.compare_arrows,
                      size: 64,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Откройте комплектующее и нажмите «Сравнить». '
                      'Можно сравнить до ${CompareState.maxItems} позиций '
                      'одной категории.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _CompareTable(
                  items: items,
                  differences: differences && items.length > 1,
                ),
              ),
            ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.items, required this.differences});
  final bool differences;

  final List<HardwareItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Объединяем характеристики всех позиций, сохраняя порядок.
    final labels = {
      for (final i in items)
        for (final spec in i.specs) spec.key: spec.label,
    };
    String? value(HardwareItem item, String key) =>
        item.specs.where((s) => s.key == key).firstOrNull?.displayValue;
    bool show(Iterable<Object?> values) =>
        !differences || values.toSet().length > 1;
    final minPrice = items.map((i) => i.price).reduce((a, b) => a < b ? a : b);

    return DataTable(
      columnSpacing: 24,
      headingRowHeight: MediaQuery.textScalerOf(context).scale(72),
      dataRowMinHeight: 52, dataRowMaxHeight: double.infinity,
      columns: [
        const DataColumn(label: Text('')),
        for (final item in items)
          DataColumn(
            label: SizedBox(
              width: 140,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DetailScreen(itemId: item.id),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.brand,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
      rows: [
        if (show(items.map((i) => i.price)))
          DataRow(
            cells: [
              const DataCell(Text('MSRP · USD')),
              for (final item in items)
                DataCell(
                  Text(
                    '\$${item.price}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: item.price == minPrice && items.length > 1
                          ? Colors.green
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        if (show(items.map((i) => i.year)))
          DataRow(
            cells: [
              const DataCell(Text('Год')),
              for (final item in items) DataCell(Text('${item.year}')),
            ],
          ),
        for (final label in labels.entries)
          if (show(items.map((i) => value(i, label.key))))
            DataRow(
              cells: [
                DataCell(
                  Text(
                    label.value,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                for (final item in items)
                  DataCell(
                    SizedBox(
                      width: 140,
                      child: Text(value(item, label.key) ?? 'Нет данных'),
                    ),
                  ),
              ],
            ),
        DataRow(
          cells: [
            const DataCell(Text('')),
            for (final item in items)
              DataCell(
                TextButton(
                  onPressed: () => context.read<CompareState>().toggle(item),
                  child: const Text('Убрать'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
