import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hardware_item.dart';
import '../screens/detail_screen.dart';
import '../state/app_state.dart';

/// Карточка комплектующего в списке.
class HardwareCard extends StatelessWidget {
  const HardwareCard({super.key, required this.item});

  final HardwareItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isFav = context.select<FavoritesState, bool>(
      (f) => f.contains(item.id),
    );
    final compared = context.select<CompareState, bool>(
      (c) => c.contains(item),
    );
    final keySpecs = item.specs.take(2).map((s) => s.value).join(' · ');

    return Card(
      color: scheme.surfaceContainerLow,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DetailScreen(itemId: item.id)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Hero(
                tag: 'icon-${item.id}',
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    item.category.icon,
                    size: 32,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.brand,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                    Text(
                      item.name,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (compared)
                      Text(
                        'В сравнении',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(
                      keySpecs,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'MSRP · ${item.price} USD',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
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
        ),
      ),
    );
  }
}
