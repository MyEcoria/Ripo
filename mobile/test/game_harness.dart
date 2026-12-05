import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ripo_eleve/api/client.dart';
import 'package:ripo_eleve/app_scope.dart';
import 'package:ripo_eleve/auth/session.dart';
import 'package:ripo_eleve/presence/presence.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Stockage de session en mémoire.
class MemoryStore implements SessionStore {
  @override
  Future<String?> readToken() async => null;
  @override
  Future<String?> readUser() async => null;
  @override
  Future<void> save(String t, String u) async {}
  @override
  Future<void> saveUser(String u) async {}
  @override
  Future<void> clear() async {}
}

/// Réponse JSON 200.
http.Response ok(Object body) =>
    http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

/// Suiveur de capteurs sans capteur (les tests n'ont pas de téléphone).
PresenceTracker quietTracker() => PresenceTracker(
  gyro: const Stream<GyroscopeEvent>.empty(),
  accel: const Stream<AccelerometerEvent>.empty(),
);

/// Affiche `screen` dans une app dont le serveur est simulé par `handler`.
Future<void> pumpGame(
  WidgetTester tester,
  Widget screen,
  Future<http.Response> Function(http.Request r) handler,
) async {
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = ApiClient(baseUrl: 'http://s/api', client: MockClient(handler));
  final session = Session(api: api, store: MemoryStore());
  await tester.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp(home: screen),
    ),
  );
  await settle(tester);
}

/// Laisse passer les appels réseau simulés et les rebuilds.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}

/// Touche le texte `label` (en le faisant défiler si besoin).
Future<void> tapText(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await settle(tester);
}
