import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../data/hardware_repository.dart';
import '../models/hardware_item.dart';
import '../state/app_state.dart';
import 'component_editor.dart';

class AdminCatalogScreen extends StatefulWidget {
  const AdminCatalogScreen({super.key, required this.repo});
  final FirestoreHardwareRepository repo;

  @override
  State<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends State<AdminCatalogScreen> {
  var bundled = <String, HardwareItem>{};
  var originals = <String, Map<String, dynamic>>{};
  var entries = <String, HardwareItem>{};
  String query = '';
  String? error;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final local = await widget.repo.fallback.fetchAll();
      final remote = await widget.repo.adminSnapshot();
      final base = {for (final i in local) i.id: i};
      final all = {
        ...base,
        for (final d in remote.entries)
          d.key: HardwareItem.fromJson(d.value, id: d.key),
      };
      if (!mounted) return;
      setState(() {
        bundled = base;
        originals = remote;
        entries = all;
      });
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось прочитать каталог: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(Map<String, HardwareItem> items) async {
    setState(() => busy = true);
    try {
      await widget.repo.publish(items, originals);
      if (!mounted) return;
      await context.read<CatalogState>().load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сохранено позиций: ${items.length}')),
      );
      await reload();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = 'Изменения не сохранены: $e';
          busy = false;
        });
      }
    }
  }

  Future<void> edit([HardwareItem? item]) async {
    final changed = await Navigator.push<HardwareItem>(
      context,
      MaterialPageRoute(
        builder: (_) => ComponentEditor(
          item: item,
          ids: entries.keys.toSet(),
          assets: bundled.values.map((i) => i.model).toSet(),
        ),
      ),
    );
    if (changed != null && mounted) await save({changed.id: changed});
  }

  Future<void> importCatalog() async {
    final candidates = bundled.values.where((i) {
      final existing = entries[i.id]!;
      return !existing.archived &&
          (!originals.containsKey(i.id) ||
              !const DeepCollectionEquality().equals(
                existing.toJson(),
                i.toJson(),
              ));
    }).toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Каталог уже синхронизирован')),
      );
      return;
    }
    final selected = candidates
        .where((i) => !originals.containsKey(i.id))
        .map((i) => i.id)
        .toSet();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, update) => AlertDialog(
          title: const Text('Импорт встроенного каталога'),
          content: SizedBox(
            width: 440,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final i in candidates)
                  CheckboxListTile(
                    title: Text(i.fullName),
                    subtitle: Text(
                      originals.containsKey(i.id)
                          ? 'Заменить облачную версию'
                          : 'Новая позиция',
                    ),
                    value: selected.contains(i.id),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        selected.add(i.id);
                      } else {
                        selected.remove(i.id);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text('Импортировать (${selected.length})'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await save({for (final id in selected) id: bundled[id]!});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.watch<AuthState>().canManageCatalog) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Нужны права администратора')),
      );
    }
    final list = entries.values
        .where((i) => i.fullName.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Управление каталогом'),
        actions: [
          IconButton(
            tooltip: 'Обновить список',
            onPressed: busy ? null : reload,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Импорт встроенных позиций',
            onPressed: busy || error != null ? null : importCatalog,
            icon: const Icon(Icons.cloud_upload_outlined),
          ),
        ],
      ),
      floatingActionButton: busy || error != null
          ? null
          : FloatingActionButton(
              tooltip: 'Создать компонент',
              onPressed: () => edit(),
              child: const Icon(Icons.add),
            ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!),
                    TextButton(
                      onPressed: reload,
                      child: const Text('Обновить список'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SearchBar(
                    hintText: 'Поиск по каталогу',
                    onChanged: (v) => setState(() => query = v),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: list.length,
                    itemBuilder: (_, index) {
                      final i = list[index];
                      return ListTile(
                        title: Text(i.fullName),
                        leading: Icon(i.category.icon),
                        subtitle: Text(
                          i.archived
                              ? 'В архиве'
                              : originals.containsKey(i.id)
                              ? 'В облаке'
                              : 'Встроенная позиция',
                        ),
                        onTap: () => edit(i),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
