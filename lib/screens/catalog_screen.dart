import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart';
import '../models/hardware_item.dart';
import '../state/app_state.dart';
import '../widgets/hardware_card.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _brand;
  String? _feature;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
    _search.clear();
    _query = '';
    _category = null;
    _brand = null;
    _feature = null;
  });
  HardwareCategory? _category;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogState>();
    final backend = context.read<Backend>();
    final candidates = catalog.search(category: _category);
    final brands = candidates.map((i) => i.brand).toSet().toList()..sort();
    final feature = _category?.filterLabel;
    final values =
        candidates
            .map((i) => feature == null ? null : i.spec(feature))
            .whereType<String>()
            .toSet()
            .toList()
          ..sort();
    final items = catalog
        .search(query: _query, category: _category)
        .where(
          (i) =>
              (_brand == null || i.brand == _brand) &&
              (_feature == null ||
                  (feature != null && i.spec(feature) == _feature)),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Каталог'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Фильтр по бренду',
            icon: Icon(
              _brand == null ? Icons.filter_alt_outlined : Icons.filter_alt,
            ),
            onSelected: (v) => setState(() => _brand = v.isEmpty ? null : v),
            initialValue: _brand ?? '',
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('Все бренды')),
              for (final brand in brands)
                PopupMenuItem(value: brand, child: Text(brand)),
            ],
          ),
          if (feature != null && values.isNotEmpty)
            PopupMenuButton<String>(
              tooltip: 'Фильтр: $feature',
              icon: const Icon(Icons.tune),
              initialValue: _feature ?? '',
              onSelected: (v) =>
                  setState(() => _feature = v.isEmpty ? null : v),
              itemBuilder: (_) => [
                PopupMenuItem(value: '', child: Text('$feature · Все')),
                for (final value in values)
                  PopupMenuItem(value: value, child: Text(value)),
              ],
            ),
          Tooltip(
            message: backend.isCloud
                ? 'Данные: Cloud Firestore'
                : 'Офлайн-режим: локальный каталог',
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Icon(backend.isCloud ? Icons.cloud_done : Icons.cloud_off),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(116),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SearchBar(
                  controller: _search,
                  hintText: 'Модель, бренд, сокет…',
                  leading: const Icon(Icons.search),
                  elevation: const WidgetStatePropertyAll(0),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _chip(null, 'Все', Icons.apps),
                    for (final c in HardwareCategory.values)
                      _chip(c, c.title, c.icon),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_brand != null || _feature != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_brand != null)
                    InputChip(
                      label: Text(_brand!),
                      onDeleted: () => setState(() => _brand = null),
                    ),
                  if (_feature != null)
                    InputChip(
                      label: Text(_feature!),
                      onDeleted: () => setState(() => _feature = null),
                    ),
                ],
              ),
            ),
          Expanded(child: _body(catalog, items)),
        ],
      ),
    );
  }

  Widget _chip(HardwareCategory? c, String label, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: FilterChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: _category == c,
      showCheckmark: false,
      onSelected: (_) => setState(() {
        _category = c;
        _brand = null;
        _feature = null;
      }),
    ),
  );

  Widget _body(CatalogState catalog, List<HardwareItem> items) {
    if (catalog.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (catalog.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(catalog.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: catalog.load,
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Ничего не найдено'),
            TextButton(
              onPressed: _reset,
              child: const Text('Сбросить фильтры и поиск'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: catalog.load,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, i) => HardwareCard(item: items[i]),
      ),
    );
  }
}
