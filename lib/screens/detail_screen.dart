import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hardware_item.dart';
import '../state/app_state.dart';
import '../utils/compatibility.dart';
import '../widgets/hardware_model_view.dart';
import 'compare_screen.dart';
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
    final isFav = context.select<FavoritesState, bool>(
      (f) => f.contains(item.id),
    );
    final inCompare = context.select<CompareState, bool>(
      (c) => c.contains(item),
    );
    final compareCount = context.select<CompareState, int>(
      (c) => c.items.length,
    );
    final interfaces = [
      for (final other in catalog.items)
        if (checkInterface(item, other) case final check?) (other, check),
    ];
    final otherChecks = interfaces
        .where((entry) => entry.$2.fits != true)
        .toList();

    final clearances = [
      for (final other in catalog.items)
        if (checkClearance(item, other) case final check?) (other, check),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(item.category.title),
        actions: [
          IconButton(
            tooltip: isFav ? 'Убрать из избранного' : 'В избранное',
            icon: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav ? scheme.error : null,
            ),
            onPressed: () => context.read<FavoritesState>().toggle(item.id),
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.fullName, style: theme.textTheme.headlineSmall),
                Text(
                  item.specs
                      .take(2)
                      .map((s) => '${s.label}: ${s.value}')
                      .join(' · '),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.view_in_ar),
                  label: const Text('3D и AR'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => ViewerScreen(item: item)),
                  ),
                ),
                OutlinedButton.icon(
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
                if (inCompare && compareCount >= 2)
                  TextButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const CompareScreen()),
                    ),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: Text('Открыть сравнение ($compareCount)'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(height: 270, child: HardwareModelView(item: item)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(item.category.icon, size: 18),
                      label: Text(item.category.title),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '\$${item.price}',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'MSRP · USD на старте продаж',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(item.description, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 4),
                Text(
                  'Год выхода: ${item.year}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                Text('Характеристики', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                _SpecTable(specs: item.specs),
                if (clearances.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Проверка габаритов',
                    style: theme.textTheme.titleMedium,
                  ),
                  for (final (other, check) in clearances)
                    ListTile(
                      leading: Icon(
                        check.fits == null
                            ? Icons.help_outline
                            : check.fits!
                            ? Icons.check_circle_outline
                            : Icons.block,
                      ),
                      title: Text(other.fullName),
                      subtitle: Text(check.reason),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DetailScreen(itemId: other.id),
                        ),
                      ),
                    ),
                ],
                if (interfaces.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Совместимость по характеристикам',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  for (final (part, check) in interfaces.where(
                    (entry) => entry.$2.fits == true,
                  ))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(part.category.icon),
                      title: Text(part.fullName),
                      subtitle: Text(check.reason),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DetailScreen(itemId: part.id),
                        ),
                      ),
                    ),
                  if (otherChecks.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        'Несовпадения и неполные данные (${otherChecks.length})',
                      ),
                      children: [
                        for (final (part, check) in otherChecks)
                          ListTile(
                            leading: Icon(
                              check.fits == null
                                  ? Icons.help_outline
                                  : Icons.block,
                            ),
                            title: Text(part.fullName),
                            subtitle: Text(check.reason),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DetailScreen(itemId: part.id),
                              ),
                            ),
                          ),
                      ],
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
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      specs[i].label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      specs[i].value,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
