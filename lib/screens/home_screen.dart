import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/auth_state.dart';
import '../state/app_state.dart';
import 'catalog_screen.dart';
import 'compare_screen.dart';
import 'detail_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const _pages = [
    CatalogScreen(),
    FavoritesScreen(),
    CompareScreen(),
    ProfileScreen(),
  ];

  /// Отладка/демонстрация: `--dart-define=OPEN_ITEM=<id>` сразу открывает карточку.
  static const _openItem = String.fromEnvironment('OPEN_ITEM');

  @override
  void initState() {
    super.initState();
    if (_openItem.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => DetailScreen(itemId: _openItem))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final favCount = context.select<FavoritesState, int>((f) => f.ids.length);
    final cmpCount = context.select<CompareState, int>((c) => c.items.length);
    final isGuest = context.select<AuthState, bool>((a) => a.isGuest);

    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.view_in_ar_outlined),
            selectedIcon: Icon(Icons.view_in_ar),
            label: 'Каталог',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: favCount > 0,
              label: Text('$favCount'),
              child: const Icon(Icons.favorite_border),
            ),
            selectedIcon: const Icon(Icons.favorite),
            label: 'Избранное',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: cmpCount > 0,
              label: Text('$cmpCount'),
              child: const Icon(Icons.compare_arrows),
            ),
            label: 'Сравнение',
          ),
          NavigationDestination(
            icon: Icon(isGuest ? Icons.person_outline : Icons.account_circle_outlined),
            selectedIcon: const Icon(Icons.account_circle),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }
}
