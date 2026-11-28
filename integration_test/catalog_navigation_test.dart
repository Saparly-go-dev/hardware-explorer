import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/main.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Каталог сохраняет запрос и бренд после сравнения двух видеокарт',
    (tester) async {
      await tester.pumpWidget(
        const HardwareExplorerApp(backend: Backend.offline()),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'GeForce');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Фильтр по бренду'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'NVIDIA'));
      await tester.pumpAndSettle();

      for (final name in ['GeForce RTX 4070 SUPER', 'GeForce RTX 4090']) {
        await tester.tap(find.text(name).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Сравнить'));
        await tester.pumpAndSettle();
        if (name.contains('4070')) {
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(find.text('Открыть сравнение (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Длина видеокарты'), findsOneWidget);
      expect(find.text('Интерфейс'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'GeForce',
      );
      expect(find.widgetWithText(InputChip, 'NVIDIA'), findsOneWidget);
      expect(find.text('В сравнении'), findsNWidgets(2));
    },
  );
}
