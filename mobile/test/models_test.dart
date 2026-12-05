import 'package:flutter_test/flutter_test.dart';
import 'package:ripo_eleve/api/models.dart';

const _assignment = {
  'id': 'a1',
  'class_name': '3e B',
  'teacher_name': 'Mme Dupont',
  'kind': 'Dissertation',
  'title': 'Le courage',
  'instructions': 'Écris',
  'due': '2026-12-05',
  'duel': true,
  'hunt': false,
  'has_submission': true,
};

void main() {
  test('User.fromJson lit tous les champs', () {
    final u = User.fromJson({
      'id': 'u1',
      'name': 'Léa Martin',
      'email': 'lea@x.fr',
      'role': 'student',
      'xp': 130,
      'level': 2,
      'xp_in_level': 30,
      'xp_per_level': 100,
      'streak': 3,
      'badges': ['Duelliste'],
    });
    expect(u.firstName, 'Léa');
    expect(u.level, 2);
    expect(u.xpInLevel, 30);
    expect(u.badges, ['Duelliste']);
    expect(u.isTeacher, isFalse);
    expect(User.fromJson(u.toJson()).streak, 3);
  });

  test('User.fromJson détecte un professeur', () {
    expect(User.fromJson({'id': 'p', 'role': 'teacher'}).isTeacher, isTrue);
  });

  test('Assignment.fromJson a des valeurs par défaut', () {
    final a = Assignment.fromJson(_assignment);
    expect(a.className, '3e B');
    expect(a.duel, isTrue);
    expect(a.hasSubmission, isTrue);
    expect(a.huntDone, isFalse);
  });

  test('Status.fromJson', () {
    final s = Status.fromJson({
      'assignment': _assignment,
      'pages': 2,
      'duel_rounds_done': 1,
      'hunt_finished': true,
      'hunt_won': false,
    });
    expect(s.pages, 2);
    expect(s.duelRoundsDone, 1);
    expect(s.huntFinished, isTrue);
    expect(s.assignment.title, 'Le courage');
  });

  test('HuntState et HuntRound', () {
    final h = HuntState.fromJson({
      'id': 'h',
      'total': 3,
      'answered': 1,
      'score': 1,
      'finished': false,
      'won': false,
      'xp': 10,
      'bonus': 5,
      'results': [
        {'correct': true, 'late': false, 'ms': 1200},
      ],
    });
    expect(h.results.single.ms, 1200);
    expect(h.bonus, 5);
    final r = HuntRound.fromJson({'index': 2, 'total': 3, 'sentence': 'Bonjour.', 'seconds': 10});
    expect((r.index, r.sentence, r.seconds), (2, 'Bonjour.', 10));
  });

  test('formatDate en français', () {
    expect(formatDate('2026-12-05'), 'samedi 5 décembre');
    expect(formatDate(''), '');
  });
}
