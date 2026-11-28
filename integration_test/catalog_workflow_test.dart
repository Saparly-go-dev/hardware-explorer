// iOS Simulator: firebase emulators:exec --project demo-hardware-explorer
// --only auth,firestore "flutter test integration_test/catalog_workflow_test.dart -d <id>"
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hardware_explorer/auth/auth_service.dart';
import 'package:hardware_explorer/data/favorites_store.dart';
import 'package:hardware_explorer/data/hardware_repository.dart';
import 'package:hardware_explorer/models/hardware_item.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Регистрация гостя, перенос избранного и публикация каталога', (
    tester,
  ) async {
    const project = 'demo-hardware-explorer';
    const host = '127.0.0.1';
    final app = await Firebase.initializeApp(
      name: 'localWorkflow',
      options: const FirebaseOptions(
        apiKey: 'A00000000000000000000000000000000000000',
        appId: '1:123456789:ios:abcdef1234567890',
        messagingSenderId: '123456789',
        projectId: project,
      ),
    );
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseFirestore.instanceFor(app: app);
    await auth.useAuthEmulator(host, 9099);
    db.settings = const Settings(persistenceEnabled: false);
    db.useFirestoreEmulator(host, 8080);
    final service = AuthService(auth, db);
    final repo = FirestoreHardwareRepository(db);
    final item = (await repo.fallback.fetchAll()).first;
    await service.signInAsGuest();
    final uid = auth.currentUser!.uid;
    expect(await service.loadRole(auth.currentUser!), UserRole.guest);
    await LocalFavoritesStore(uid, true).save({item.id});
    expect((await db.collection('users').doc(uid).get()).exists, isFalse);
    expect(await repo.fetchAll(), isNotEmpty);
    expect((await db.collection('components').get()).docs, isEmpty);

    final email = 'workflow-$uid@example.test';
    const password = 'Workflow12345';
    await service.signUpWithEmail(
      name: 'Тест',
      email: email,
      password: password,
    );
    expect(auth.currentUser!.uid, uid);
    expect(await FirestoreFavoritesStore(db, uid).load(), {item.id});
    expect((await db.collection('users').doc(uid).get()).get('favorites'), [
      item.id,
    ]);
    await service.signOut();
    await service.signInWithEmail(email, password);
    await service.sendPasswordReset(email);
    await expectLater(
      repo.publish({item.id: item}, {}),
      throwsA(isA<FirebaseException>()),
    );

    // Создаём роль только в локальном эмуляторе правил.
    final http = HttpClient();
    try {
      final req = await http.patchUrl(
        Uri.parse(
          'http://$host:8080/v1/projects/$project/databases/(default)/documents/admins/$uid',
        ),
      );
      req.headers.set('Authorization', 'Bearer owner');
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'fields': {
            'test': {'booleanValue': true},
          },
        }),
      );
      final response = await req.close();
      expect(
        response.statusCode,
        200,
        reason: await utf8.decodeStream(response),
      );
    } finally {
      http.close(force: true);
    }
    expect(await service.loadRole(auth.currentUser!), UserRole.admin);
    await repo.publish({item.id: item}, {});
    final before = await repo.adminSnapshot();
    final changed = HardwareItem.fromJson({...item.toJson(), 'price': 123});
    await repo.publish({item.id: changed}, before);
    await expectLater(
      repo.publish({item.id: item}, before),
      throwsA(isA<StateError>()),
    );
    final archived = HardwareItem.fromJson({
      ...changed.toJson(),
      'archived': true,
    });
    await repo.publish({item.id: archived}, await repo.adminSnapshot());
    expect((await repo.fetchAll()).any((i) => i.id == item.id), isFalse);
    await service.signOut();
  });
}
