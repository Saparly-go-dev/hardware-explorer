import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hardware_item.dart';
import '../state/app_state.dart';
import 'detail_screen.dart';

/// Таблица сравнения характеристик (до 3 комплектующих одной категории).
class CompareScreen extends StatelessWidget {
  const CompareScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final compare = context.watch<CompareState>();
    final items = compare.items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Сравнение'),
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
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.compare_arrows,
                      size: 64, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 12),
                  const Text(
                      'Откройте комплектующее и нажмите «Сравнить». '
                      'Можно сравнить до ${CompareState.maxItems} позиций '
                      'одной категории.',
                      textAlign: TextAlign.center),
                ]),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _CompareTable(items: items),
              ),
            ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  const _CompareTable({required this.items});

  final List<HardwareItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Объединяем характеристики всех позиций, сохраняя порядок.
    final labels = <String>{for (final i in items) ...i.specs.map((s) => s.label)};
    final minPrice = items.map((i) => i.price).reduce((a, b) => a < b ? a : b);

    return DataTable(
      columnSpacing: 24,
      headingRowHeight: 72,
      columns: [
        const DataColumn(label: Text('')),
        for (final item in items)
          DataColumn(
            label: SizedBox(
              width: 140,
              child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DetailScreen(itemId: item.id))),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.brand,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.primary)),
                    Text(item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall),
                  ],
                ),
              ),
            ),
          ),
      ],
      rows: [
        DataRow(cells: [
          const DataCell(Text('Цена')),
          for (final item in items)
            DataCell(Text('\$${item.price}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: item.price == minPrice && items.length > 1
                      ? Colors.green
                      : null,
                ))),
        ]),
        DataRow(cells: [
          const DataCell(Text('Год')),
          for (final item in items) DataCell(Text('${item.year}')),
        ]),
        for (final label in labels)
          DataRow(cells: [
            DataCell(Text(label,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant))),
            for (final item in items)
              DataCell(SizedBox(
                  width: 140, child: Text(item.spec(label) ?? '—'))),
          ]),
        DataRow(cells: [
          const DataCell(Text('')),
          for (final item in items)
            DataCell(TextButton(
              onPressed: () => context.read<CompareState>().toggle(item),
              child: const Text('Убрать'),
            )),
        ]),
      ],
    );
  }
}
