import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/data/hardware_repository.dart';
import 'package:hardware_explorer/widgets/hardware_model_view.dart';
import 'package:integration_test/integration_test.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 40));
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await tester.pump();
  }
  expect(condition(), isTrue);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Все встроенные GLB загружаются в мобильном просмотрщике', (
    tester,
  ) async {
    final items = await const LocalHardwareRepository().fetchAll();
    for (final item in items) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HardwareModelView(item: item)),
        ),
      );
      final deadline = DateTime.now().add(const Duration(seconds: 40));
      bool loaded = false;
      while (!loaded && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await tester.pump();
        final views = tester.widgetList<WebViewWidget>(
          find.byType(WebViewWidget),
        );
        if (views.isEmpty) continue;
        final result = await views.single.platform.params.controller
            .runJavaScriptReturningResult(
              "Boolean(document.querySelector('model-viewer')?.loaded)",
            );
        loaded = result == true || result == 1 || result.toString() == 'true';
      }
      expect(loaded, isTrue, reason: item.model);
      await waitFor(
        tester,
        () => find.byType(LinearProgressIndicator).evaluate().isEmpty,
      );
    }
  });

  testWidgets(
    'Ошибка внешней модели, встроенная копия и повтор после восстановления',
    (tester) async {
      final items = await const LocalHardwareRepository().fetchAll();
      final local = items.first;
      final model = await rootBundle.load(local.model);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var available = false;
      server.listen((request) async {
        request.response.headers.set('Access-Control-Allow-Origin', '*');
        request.response.headers.set('Cache-Control', 'no-store');
        if (available) {
          request.response.headers.contentType = ContentType(
            'model',
            'gltf-binary',
          );
          request.response.add(
            model.buffer.asUint8List(model.offsetInBytes, model.lengthInBytes),
          );
        } else {
          request.response.statusCode = HttpStatus.serviceUnavailable;
        }
        await request.response.close();
      });
      final cloud = local.withModel(
        'http://127.0.0.1:${server.port}/model.glb',
      );
      final item = FirestoreHardwareRepository.merge(
        cloud: [cloud],
        bundled: [local],
      ).single;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: HardwareModelView(item: item)),
        ),
      );
      final fallback = find.text('Открыть встроенную модель');
      await waitFor(tester, () => fallback.evaluate().isNotEmpty);
      await tester.tap(fallback);
      await tester.pump();
      final original = find.text('Загрузить исходную модель');
      await waitFor(tester, () => original.evaluate().isNotEmpty);
      await tester.tap(original);
      await tester.pump();
      final retry = find.text('Повторить');
      await waitFor(tester, () => retry.evaluate().isNotEmpty);
      available = true;
      await tester.tap(retry);
      await tester.pump();
      await waitFor(
        tester,
        () => find.byType(LinearProgressIndicator).evaluate().isEmpty,
      );
      expect(retry, findsNothing);
      expect(original, findsNothing);
    },
  );
}
