import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ripo_eleve/api/client.dart';
import 'package:ripo_eleve/auth/session.dart';
import 'package:ripo_eleve/deep_link.dart';
import 'package:ripo_eleve/main.dart';
import 'package:ripo_eleve/screens/check_email_screen.dart';
import 'package:ripo_eleve/screens/confirmation_screen.dart';
import 'package:ripo_eleve/screens/connexion_screen.dart';

import 'game_harness.dart';

http.Response fail(int status, String msg) =>
    http.Response(jsonEncode({'error': msg}), status, headers: {'content-type': 'application/json'});

void main() {
  group('deepLinkRoute', () {
    test('reconnaît /confirmer?token=', () {
      expect(deepLinkRoute('/confirmer?token=abc')?.settings.name, '/confirmer');
    });
    test('rejette le reste', () {
      for (final n in [null, '/', '/autre?token=abc', '/confirmer', '/confirmer?token=', '::']) {
        expect(deepLinkRoute(n), isNull, reason: '$n');
      }
      expect(deepLinkRoute('/confirmer?token=${'a' * 600}'), isNull);
    });
  });

  group('écran de confirmation', () {
    testWidgets('succès élève', (tester) async {
      String? body;
      await pumpGame(tester, const ConfirmationScreen(token: 'T1'), (r) async {
        body = r.body;
        return ok({'ok': true, 'email': 'a@x.fr', 'role': 'student'});
      });
      expect(jsonDecode(body!)['token'], 'T1');
      expect(find.text('Adresse vérifiée !'), findsOneWidget);
      expect(find.text('Dernière étape : connecte-toi pour activer ton compte.'), findsOneWidget);
      expect(find.text('Me connecter'), findsOneWidget);
    });

    testWidgets('professeur', (tester) async {
      await pumpGame(
        tester,
        const ConfirmationScreen(token: 'T1'),
        (_) async => ok({'ok': true, 'email': 'a@x.fr', 'role': 'teacher'}),
      );
      expect(find.textContaining('site web'), findsOneWidget);
      expect(find.text('Me connecter'), findsNothing);
    });

    testWidgets('lien invalide', (tester) async {
      await pumpGame(tester, const ConfirmationScreen(token: 'T1'), (_) async => fail(400, 'Lien expiré.'));
      expect(find.text('Lien expiré.'), findsOneWidget);
      expect(find.text('Retour à la connexion'), findsOneWidget);
    });
  });

  group('inscription en attente', () {
    testWidgets('écran Vérifie tes emails : renvoi', (tester) async {
      String? path;
      await pumpGame(tester, const CheckEmailScreen(email: 'lea@x.fr'), (r) async {
        path = r.url.path;
        return ok({'ok': true});
      });
      expect(find.textContaining('lea@x.fr'), findsOneWidget);
      await tapText(tester, "Renvoyer l'email");
      expect(path, '/api/auth/resend');
      expect(find.text('Email renvoyé.'), findsOneWidget);
    });

    test('Session.register renvoie l’email en attente, sans connexion', () async {
      final s = Session(
        api: ApiClient(
          baseUrl: 'http://s/api',
          client: MockClient((_) async => ok({'pending': true, 'email': 'lea@x.fr'})),
        ),
        store: MemoryStore(),
      );
      final r = await s.register(firstName: 'L', lastName: 'M', email: 'lea@x.fr', password: 'secret123');
      expect(r, 'lea@x.fr');
      expect(s.user, isNull);
    });
  });

  test('login joint confirm_token si l’email correspond, puis oublie le lien', () async {
    final bodies = <Map<String, dynamic>>[];
    final s = Session(
      api: ApiClient(
        baseUrl: 'http://s/api',
        client: MockClient((r) async {
          bodies.add(jsonDecode(r.body) as Map<String, dynamic>);
          return ok({
            'token': 't',
            'user': {
              'id': 'u1',
              'name': 'L',
              'email': 'lea@x.fr',
              'role': 'student',
              'xp': 0,
              'level': 1,
              'xp_in_level': 0,
              'xp_per_level': 100,
              'streak': 0,
              'badges': <String>[],
            },
          });
        }),
      ),
      store: MemoryStore(),
    );
    s.setPendingConfirmation('Lea@X.fr', 'TOK');
    await s.login('autre@x.fr', 'secret123');
    expect(bodies.last.containsKey('confirm_token'), isFalse);
    s.setPendingConfirmation('Lea@X.fr', 'TOK');
    await s.login(' LEA@x.fr ', 'secret123');
    expect(bodies.last['confirm_token'], 'TOK');
    expect(s.pendingConfirmation, isNull);
    s.setPendingConfirmation('lea@x.fr', 'TOK');
    await s.logout();
    expect(s.pendingConfirmation, isNull);
  });

  testWidgets('connexion refusée 403 serveur : lien de renvoi', (tester) async {
    var resent = false;
    await pumpGame(tester, const ConnexionScreen(), (r) async {
      if (r.url.path.endsWith('/resend')) {
        resent = true;
        return ok({'ok': true});
      }
      return fail(403, 'Confirme d’abord ton adresse email.');
    });
    await tester.enterText(find.byType(TextField).first, 'lea@x.fr');
    await tester.enterText(find.byType(TextField).last, 'secret123');
    await tester.tap(find.text('Me connecter').last);
    await settle(tester);
    await tapText(tester, "Renvoyer l'email de confirmation");
    expect(resent, isTrue);
    expect(find.text('Email renvoyé.'), findsOneWidget);
  });

  testWidgets('démarrage à froid sur /confirmer : écran de confirmation au-dessus de l’accueil', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/confirmer?token=T9';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final session = Session(
      api: ApiClient(
        baseUrl: 'http://s/api',
        client: MockClient((_) async => ok({'ok': true, 'email': 'a@x.fr', 'role': 'student'})),
      ),
      store: MemoryStore(),
    );
    await tester.pumpWidget(RipoApp(session: session));
    await settle(tester);
    expect(find.byType(ConfirmationScreen), findsOneWidget);
    await tapText(tester, 'Me connecter');
    await tester.pumpAndSettle();
    expect(find.byType(ConnexionScreen), findsOneWidget);
    expect(session.pendingConfirmation?.token, 'T9');
    expect(find.text('a@x.fr'), findsOneWidget);
    expect(find.text('Connecte-toi pour activer ton compte.'), findsOneWidget);
  });

  testWidgets('route inconnue au démarrage : accueil, sans erreur', (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/nimporte/quoi';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final session = Session(
      api: ApiClient(baseUrl: 'http://s/api', client: MockClient((_) async => ok({}))),
      store: MemoryStore(),
    );
    await tester.pumpWidget(RipoApp(session: session));
    await settle(tester);
    expect(find.byType(ConnexionScreen), findsOneWidget);
  });
}
