import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/models/hardware_item.dart';
import 'package:hardware_explorer/screens/compare_screen.dart';
import 'package:hardware_explorer/screens/component_editor.dart';
import 'package:hardware_explorer/state/app_state.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final catalog = (jsonDecode(
    File('assets/data/catalog.json').readAsStringSync(),
  ) as List).map((json) => HardwareItem.fromJson(json)).toList();

  for (final brightness in Brightness.values) {
    testWidgets('Сравнение на узком экране · ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final compare = CompareState();
      for (final gpu
          in catalog.where((i) => i.category == HardwareCategory.gpu).take(2)) {
        compare.toggle(gpu);
      }
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: compare,
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.6)),
              child: child!,
            ),
            home: const CompareScreen(),
          ),
        ),
      );
      expect(find.text('Интерфейс'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Интерфейс'), findsNothing);
      expect(find.text('Длина видеокарты'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Редактор сохраняет ID и структурированные размеры при архивировании',
    (tester) async {
      final item = catalog.firstWhere(
        (i) => i.category == HardwareCategory.gpu,
      );
      HardwareItem? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  saved = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ComponentEditor(
                        item: item,
                        ids: {item.id},
                        assets: {item.model},
                      ),
                    ),
                  );
                },
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.ensureVisible(find.text('Сохранить'));
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(saved?.toJson(), {...item.toJson(), 'archived': true});
    },
  );
}
