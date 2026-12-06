import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ripo_eleve/screens/duel_screen.dart';
import 'package:ripo_eleve/speech/dictation.dart';

import 'game_harness.dart';

Map<String, dynamic> status({int done = 0, String mode = 'Au choix'}) => {
  'assignment': {'id': 'a1', 'kind': 'Dissertation', 'title': 'Le vent', 'answer_mode': mode},
  'pages': 1,
  'duel_rounds_done': done,
  'hunt_finished': false,
  'hunt_won': false,
};

/// Dictée simulée : renvoie tout de suite des mots.
class FakeDictation implements Dictation {
  int prepared = 0;

  @override
  Future<bool> prepare({void Function()? onEnd}) async {
    prepared++;
    return true;
  }

  @override
  Future<bool> start({required void Function(String words) onWords, required void Function() onEnd}) async {
    onWords('je dis');
    onWords('ma réplique');
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  late List<Map<String, dynamic>> answers;
  late DateTime clock;
  late Map<String, dynamic> startBody;
  late Map<String, dynamic> statusBody;
  late int abandons;
  late int abandonFailures;
  late int starts;

  /// Retient les réponses du serveur pour simuler un réseau lent (null = réponse immédiate).
  Completer<void>? gate;

  Future<http.Response> server(http.Request r) async {
    final path = r.url.path;
    if (path.endsWith('/status')) return ok(statusBody);
    if (path.endsWith('/duel/start')) {
      starts++;
      await gate?.future;
      return ok(startBody);
    }
    if (path.endsWith('/duel/abandon')) {
      abandons++;
      if (abandonFailures > 0) {
        abandonFailures--;
        return http.Response('{}', 500);
      }
      return ok({'cancelled': true});
    }
    if (path.endsWith('/duel/answer')) {
      await gate?.future;
      answers.add(jsonDecode(r.body) as Map<String, dynamic>);
      return ok({'done': answers.length >= 2, 'gained': 50, 'xp': 50});
    }
    return http.Response('{}', 404);
  }

  setUp(() {
    answers = [];
    starts = 0;
    gate = null;
    abandons = 0;
    abandonFailures = 0;
    clock = DateTime(2026, 1, 1, 12);
    statusBody = status();
    startBody = {
      'done': false,
      'round': 1,
      'question': 'Pourquoi le vent ?',
      'seconds': 60,
      'remaining': 42,
      'restarted': true,
    };
  });

  Future<void> open(WidgetTester tester, {Dictation? dictation}) => pumpGame(
    tester,
    DuelScreen(
      assignmentId: 'a1',
      presence: quietTracker(),
      dictation: dictation ?? FakeDictation(),
      now: () => clock,
    ),
    server,
  );

  testWidgets('attente → manche : question, message de reprise, chrono du serveur', (tester) async {
    final dictation = FakeDictation();
    await open(tester, dictation: dictation);
    expect(find.text('Manche 1 sur 2'), findsOneWidget);
    expect(find.text('Prêt pour le duel ?'), findsOneWidget);
    expect(find.text('Ton devoir · Dissertation'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);

    await tapText(tester, 'Lancer la manche');
    expect(dictation.prepared, 1);
    expect(find.text('Pourquoi le vent ?'), findsOneWidget);
    expect(find.text('Le défi, sur ta copie'), findsOneWidget);
    expect(find.text('Tu avais quitté la manche : voici une nouvelle question.'), findsOneWidget);
    expect(find.text('0:42'), findsOneWidget);

    clock = clock.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:40'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('réseau lent : roue sur le bouton, second appui ignoré', (tester) async {
    await open(tester);
    gate = Completer<void>();
    await tester.tap(find.text('Lancer la manche'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Lancer la manche'), warnIfMissed: false);
    gate!.complete();
    await settle(tester);
    expect(starts, 1);
    expect(find.text('Pourquoi le vent ?'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), 'Parce que la pression change.');
    gate = Completer<void>();
    await tester.tap(find.text('Envoyer ma réplique'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Envoyer ma réplique'), warnIfMissed: false);
    await tester.pump();
    gate!.complete();
    await settle(tester);
    expect(answers, hasLength(1));
    expect(find.text('Manche 2 sur 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('réponse écrite : refus si vide, puis envoi avec présence et retour à l’attente', (
    tester,
  ) async {
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    await tapText(tester, 'Envoyer ma réplique');
    expect(find.text('Écris ta réplique avant d’envoyer.'), findsOneWidget);
    expect(answers, isEmpty);

    await tester.enterText(find.byType(EditableText), 'Parce que la pression change.');
    await tapText(tester, 'Envoyer ma réplique');
    expect(answers.single['answer'], 'Parce que la pression change.');
    expect(answers.single['presence'], containsPair('hidden_ms', 0));
    expect(find.text('Manche 2 sur 2'), findsOneWidget);
    expect(find.text('+ 50 XP ! La contre-attaque arrive'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('réponse à l’oral : dictée → texte envoyé ; onglets seulement si « Au choix »', (tester) async {
    await open(tester, dictation: FakeDictation());
    await tapText(tester, 'Lancer la manche');
    expect(find.text('À l’écrit'), findsOneWidget);
    await tapText(tester, 'À l’oral');
    expect(find.text('Touche le micro et explique à voix haute'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Commencer à parler'));
    await settle(tester);
    expect(find.text('« je dis ma réplique »'), findsOneWidget);
    await tapText(tester, 'Envoyer ma réplique');
    expect(answers.single['answer'], 'je dis ma réplique');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mode « À l’oral » seul : pas d’onglets', (tester) async {
    statusBody = status(mode: 'À l’oral');
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    expect(find.text('À l’écrit'), findsNothing);
    expect(find.text('Touche le micro et explique à voix haute'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('duel déjà terminé : écran de fin avec la suite vers la chasse', (tester) async {
    statusBody = status(done: 2);
    await open(tester);
    expect(find.text('Défi terminé'), findsOneWidget);
    expect(find.text('Duel remporté !'), findsOneWidget);
    expect(find.text('Enchaîner avec « Qui a écrit ça ? »'), findsOneWidget);
  });

  testWidgets('quitter l’appli pendant la manche annule le test, « Recommencer » le relance', (tester) async {
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    await leave(tester);
    expect(abandons, 1);
    expect(find.text('Test annulé'), findsOneWidget);
    expect(find.text('Retour à la salle de jeux'), findsOneWidget);

    await tapText(tester, 'Recommencer');
    expect(find.text('Prêt pour le duel ?'), findsOneWidget);
    expect(find.text('Manche 1 sur 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quitter l’appli entre les deux manches annule aussi', (tester) async {
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    await tester.enterText(find.byType(EditableText), 'Réponse.');
    await tapText(tester, 'Envoyer ma réplique');
    expect(find.text('Manche 2 sur 2'), findsOneWidget);
    await leave(tester);
    expect(abandons, 1);
    expect(find.text('Test annulé'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('« inactive » seul n’annule pas, ni quitter avant de commencer', (tester) async {
    await open(tester);
    await leave(tester);
    expect(abandons, 0);
    expect(find.text('Test annulé'), findsNothing);

    await tapText(tester, 'Lancer la manche');
    await leave(tester, AppLifecycleState.inactive);
    expect(abandons, 0);
    expect(find.text('Test annulé'), findsNothing);
    expect(find.text('Pourquoi le vent ?'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('abandon en échec : un seul nouvel essai au retour dans l’appli', (tester) async {
    abandonFailures = 1;
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    await leave(tester, AppLifecycleState.paused, false);
    expect(abandons, 1);
    goTo(tester, AppLifecycleState.resumed);
    await settle(tester);
    expect(abandons, 2);
    await leave(tester);
    expect(abandons, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quitter l’écran en cours de test annule', (tester) async {
    await open(tester);
    await tapText(tester, 'Lancer la manche');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
    expect(abandons, 1);
  });
}
