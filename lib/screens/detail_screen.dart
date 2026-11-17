import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hardware_item.dart';
import '../state/app_state.dart';
import '../utils/compatibility.dart';
import '../widgets/hardware_model_view.dart';
import 'viewer_screen.dart';

/// Карточка комплектующего: 3D-модель, описание, характеристики,
/// совместимые компоненты.
class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogState>();
    final item = catalog.byId(itemId);
    if (item == null) {
      return const Scaffold(body: Center(child: Text('Не найдено')));
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isFav = context.select<FavoritesState, bool>((f) => f.contains(item.id));
    final inCompare = context.select<CompareState, bool>((c) => c.contains(item));
    final compatible = findCompatible(item, catalog.items);

    return Scaffold(
      appBar: AppBar(
        title: Text(item.fullName),
        actions: [
          IconButton(
            tooltip: isFav ? 'Убрать из избранного' : 'В избранное',
            icon: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                color: isFav ? scheme.error : null),
            onPressed: () => context.read<FavoritesState>().toggle(item.id),
          ),
        ],
      ),
      body: ListView(
        children: [
          SizedBox(height: 320, child: HardwareModelView(item: item)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.view_in_ar),
                  label: const Text('3D и AR'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ViewerScreen(item: item))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: Icon(inCompare ? Icons.check : Icons.compare_arrows),
                  label: Text(inCompare ? 'В сравнении' : 'Сравнить'),
                  onPressed: () {
                    final error = context.read<CompareState>().toggle(item);
                    if (error != null) {
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(error)));
                    }
                  },
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Chip(
                    avatar: Icon(item.category.icon, size: 18),
                    label: Text(item.category.title),
                  ),
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('\$${item.price}',
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text('цена на старте продаж',
                          style: theme.textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ]),
                const SizedBox(height: 8),
                Text(item.description, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 4),
                Text('Год выхода: ${item.year}',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 20),
                Text('Характеристики', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                _SpecTable(specs: item.specs),
                if (compatible.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Совместимые комплектующие',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  for (final c in compatible)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(c.item.category.icon),
                      title: Text(c.item.fullName),
                      subtitle: Text(c.reason),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => DetailScreen(itemId: c.item.id))),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SpecTable extends StatelessWidget {
  const _SpecTable({required this.specs});

  final List<Spec> specs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        children: [
          for (var i = 0; i < specs.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Text(specs[i].label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
                Expanded(
                  child: Text(specs[i].value,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}
