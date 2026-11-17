import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../widgets/hardware_card.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogState>();
    final favs = context.watch<FavoritesState>();
    final items = catalog.items.where((i) => favs.contains(i.id)).toList();
    final total = items.fold<num>(0, (sum, i) => sum + i.price);

    return Scaffold(
      appBar: AppBar(title: const Text('Избранное')),
      body: items.isEmpty
          ? const _Empty()
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final item in items) ...[
                  HardwareCard(item: item),
                  const SizedBox(height: 8),
                ],
                ListTile(
                  title: const Text('Итого по избранному'),
                  trailing: Text('\$$total',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.favorite_border,
              size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          const Text('Нажмите ♡ на карточке комплектующего, '
              'чтобы добавить его в избранное',
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
