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
  String _query = '';
  HardwareCategory? _category;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogState>();
    final backend = context.read<Backend>();
    final items = catalog.search(query: _query, category: _category);

    return Scaffold(
      appBar: AppBar(
        title: const Text('3D Hardware Explorer'),
        actions: [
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
                  hintText: 'Поиск: модель, бренд, сокет…',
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
      body: _body(catalog, items),
    );
  }

  Widget _chip(HardwareCategory? c, String label, IconData icon) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FilterChip(
          avatar: Icon(icon, size: 18),
          label: Text(label),
          selected: _category == c,
          showCheckmark: false,
          onSelected: (_) => setState(() => _category = c),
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(catalog.error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
                onPressed: catalog.load, child: const Text('Повторить')),
          ]),
        ),
      );
    }
    if (items.isEmpty) {
      return const Center(child: Text('Ничего не найдено'));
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
