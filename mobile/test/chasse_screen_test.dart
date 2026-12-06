import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ripo_eleve/screens/chasse_screen.dart';

import 'game_harness.dart';

Map<String, dynamic> state({int answered = 0, bool finished = false, int score = 0}) => {
  'id': 'h1',
  'total': 2,
  'answered': answered,
  'score': score,
  'finished': finished,
  'won': finished,
  'xp': 100,
  'bonus': 0,
  'results': <Object>[],
};

Map<String, dynamic> status({required int duelDone}) => {
  'assignment': {'id': 'a1', 'duel': true, 'hunt': true},
  'pages': 1,
  'duel_rounds_done': duelDone,
  'hunt_finished': false,
  'hunt_won': false,
};

void main() {
  late List<Map<String, dynamic>> answers;
  late DateTime clock;
  late int abandons;
  late int starts;
  late int nexts;

  /// Retient les réponses du serveur pour simuler un réseau lent (null = réponse immédiate).
  Completer<void>? gate;

  Future<http.Response> server(http.Request r, {int duelDone = 2}) async {
    final path = r.url.path;
    if (path.endsWith('/hunt/start')) {
      starts++;
      return ok(state());
    }
    if (path.endsWith('/abandon')) {
      abandons++;
      return ok({'cancelled': true});
    }
    if (path.endsWith('/status')) return ok(status(duelDone: duelDone));
    if (path.endsWith('/next')) {
      nexts++;
      await gate?.future;
      return ok({'index': 1, 'total': 2, 'sentence': 'Il fait beau.', 'seconds': 10});
    }
    if (path.endsWith('/answer')) {
      await gate?.future;
      answers.add(jsonDecode(r.body) as Map<String, dynamic>);
      return ok({
        'correct': true,
        'late': false,
        'was_original': true,
        'original': 'Il fait beau.',
        'state': state(answered: 2, finished: true, score: 2),
      });
    }
    return http.Response('{}', 404);
  }

  setUp(() {
    answers = [];
    abandons = 0;
    starts = 0;
    nexts = 0;
    gate = null;
    clock = DateTime(2026, 1, 1, 12);
  });

  Future<void> open(WidgetTester tester, {int duelDone = 2}) => pumpGame(
    tester,
    ChasseScreen(assignmentId: 'a1', presence: quietTracker(), now: () => clock),
    (r) => server(r, duelDone: duelDone),
  );

  Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('intro → phrase → réponse avec présence → verdict → score → coffre', (tester) async {
    await open(tester);
    expect(find.text('Qui a écrit ça ?'), findsOneWidget);
    expect(find.text('2 phrases à juger'), findsOneWidget);

    await tapText(tester, 'Commencer');
    expect(find.text('« Il fait beau. »'), findsOneWidget);
    expect(find.text('Phrase 1 sur 2'), findsOneWidget);
    expect(find.text('10 s'), findsOneWidget);

    await tapText(tester, 'C’est ma phrase');
    expect(answers.single['mine'], true);
    expect(answers.single['presence'], {'hand': null, 'facing': null, 'hidden_ms': 0});
    expect(find.text('Bien vu !'), findsOneWidget);
    expect(find.text('C’était bien ta phrase.'), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);

    await tapText(tester, 'Voir mon score');
    expect(find.text('2 / 2 phrases reconnues'), findsOneWidget);
    expect(find.text('Tu connais bien ta copie : badge Œil de lynx !'), findsOneWidget);
    expect(find.text('Ouvrir mon coffre'), findsOneWidget);
    expect(find.text('Retour à la salle de jeux'), findsOneWidget);
    await close(tester);
  });

  testWidgets('réseau lent : roue sur le choix fait, l’autre bouton bloqué, un seul envoi', (tester) async {
    await open(tester);
    gate = Completer<void>();
    await tester.tap(find.text('Commencer'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Commencer'), warnIfMissed: false);
    gate!.complete();
    await settle(tester);
    expect(nexts, 1);

    gate = Completer<void>();
    await tester.tap(find.text('Ce n’est pas la mienne'));
    await tester.pump();
    expect(find.bySemanticsLabel('Ce n’est pas la mienne, envoi en cours'), findsOneWidget);
    await tester.tap(find.text('C’est ma phrase'), warnIfMissed: false);
    await tester.pump();
    gate!.complete();
    await settle(tester);
    expect(answers.single['mine'], false);
    await close(tester);
  });

  testWidgets('à 0 seconde, la réponse part automatiquement avec mine = null', (tester) async {
    await open(tester);
    await tapText(tester, 'Commencer');
    clock = clock.add(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('6 s'), findsOneWidget);
    expect(answers, isEmpty);

    clock = clock.add(const Duration(seconds: 7));
    await tester.pump(const Duration(milliseconds: 250));
    await settle(tester);
    expect(answers, hasLength(1));
    expect(answers.single['mine'], isNull);
    await close(tester);
  });

  testWidgets('pas de bouton coffre tant que le duel n’est pas terminé', (tester) async {
    await open(tester, duelDone: 0);
    await tapText(tester, 'Commencer');
    await tapText(tester, 'Ce n’est pas la mienne');
    expect(answers.single['mine'], false);
    await tapText(tester, 'Voir mon score');
    expect(find.text('Ouvrir mon coffre'), findsNothing);
    expect(find.text('Retour à la salle de jeux'), findsOneWidget);
    await close(tester);
  });

  testWidgets('quitter l’appli pendant le jeu annule, « Recommencer » relance l’intro', (tester) async {
    await open(tester);
    await tapText(tester, 'Commencer');
    await leave(tester);
    expect(abandons, 1);
    expect(find.text('Test annulé'), findsOneWidget);
    expect(find.text('Retour à la salle de jeux'), findsOneWidget);

    await tapText(tester, 'Recommencer');
    expect(starts, 2);
    expect(find.text('2 phrases à juger'), findsOneWidget);
    await close(tester);
  });

  testWidgets('« inactive » seul n’annule pas, ni quitter avant « Commencer »', (tester) async {
    await open(tester);
    await leave(tester);
    expect(abandons, 0);
    expect(find.text('Test annulé'), findsNothing);

    await tapText(tester, 'Commencer');
    await leave(tester, AppLifecycleState.inactive);
    expect(abandons, 0);
    expect(find.text('« Il fait beau. »'), findsOneWidget);
    await close(tester);
  });

  testWidgets('après la fin du jeu, quitter l’appli n’annule plus', (tester) async {
    await open(tester);
    await tapText(tester, 'Commencer');
    await tapText(tester, 'C’est ma phrase');
    await leave(tester);
    expect(abandons, 0);
    expect(find.text('Test annulé'), findsNothing);
    await close(tester);
  });

  testWidgets('quitter l’écran en cours de jeu annule', (tester) async {
    await open(tester);
    await tapText(tester, 'Commencer');
    await close(tester);
    await tester.pump(const Duration(milliseconds: 10));
    expect(abandons, 1);
  });
}
