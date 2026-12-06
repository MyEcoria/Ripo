import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:ripo_eleve/api/models.dart';
import 'package:ripo_eleve/screens/devoirs_screen.dart';

import 'game_harness.dart';

const _me = {'id': 'u1', 'name': 'Léa Martin', 'email': 'lea@x.fr', 'role': 'student'};

/// Serveur simulé : une invitation (avec ou sans classe quittée), journal des appels.
Future<http.Response> Function(http.Request) server(List<String> calls, {String? replaces}) {
  var pending = true;
  return (r) async {
    calls.add('${r.method} ${r.url.path}');
    final path = r.url.path;
    if (path.endsWith('/me')) return ok(_me);
    if (path.endsWith('/assignments')) return ok(<Object>[]);
    if (path.endsWith('/invitations')) {
      return ok([
        if (pending)
          {
            'id': 'c2',
            'name': '1re C',
            'subject': 'Français',
            'teacher_name': 'M. Roy',
            'replaces': replaces,
          },
      ]);
    }
    if (path.endsWith('/accept')) {
      pending = false;
      return ok({
        'class': {'id': 'c2'},
        'left': replaces,
      });
    }
    if (path.endsWith('/decline')) {
      pending = false;
      return ok({'ok': true});
    }
    return http.Response('{}', 404);
  };
}

void main() {
  test('Invitation.fromJson lit la classe quittée', () {
    final i = Invitation.fromJson({'id': 'c', 'name': '2de B', 'subject': 'Français', 'replaces': '2de A'});
    expect(i.classId, 'c');
    expect(i.replaces, '2de A');
    expect(Invitation.fromJson({'id': 'c'}).replaces, isNull);
  });

  testWidgets('accepter une invitation sans changement de classe', (tester) async {
    final calls = <String>[];
    await pumpGame(tester, const DevoirsScreen(), server(calls));
    expect(find.text('M. Roy t’invite dans la classe 1re C'), findsOneWidget);
    await tester.tap(find.text('Accepter'));
    await settle(tester);
    expect(calls, contains('POST /api/classes/c2/accept'));
    expect(find.text('Bienvenue dans la classe 1re C !'), findsOneWidget);
    expect(find.text('Accepter'), findsNothing);
  });

  testWidgets('changer de classe demande confirmation', (tester) async {
    final calls = <String>[];
    await pumpGame(tester, const DevoirsScreen(), server(calls, replaces: '2de B'));
    expect(find.text('Tu quitteras la classe 2de B.'), findsOneWidget);
    await tester.tap(find.text('Accepter'));
    await settle(tester);
    expect(find.text('Changer de classe ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await settle(tester);
    expect(calls.where((c) => c.endsWith('/accept')), isEmpty);
    await tester.tap(find.text('Accepter'));
    await settle(tester);
    await tester.tap(find.text('Changer de classe'));
    await settle(tester);
    expect(calls, contains('POST /api/classes/c2/accept'));
    expect(find.text('Tu as quitté la classe 2de B pour la classe 1re C.'), findsOneWidget);
  });

  testWidgets('refuser une invitation', (tester) async {
    final calls = <String>[];
    await pumpGame(tester, const DevoirsScreen(), server(calls));
    await tester.tap(find.text('Refuser'));
    await settle(tester);
    expect(calls, contains('POST /api/classes/c2/decline'));
    expect(find.text('Invitation refusée.'), findsOneWidget);
  });
}
