/// Réponses de l'API pour le duel, « Qui a écrit ça ? » et le coffre.
library;

import 'models.dart';

/// Manche du duel (`POST /assignments/{id}/duel/start`).
class DuelRound {
  /// Construit une manche.
  const DuelRound({
    required this.done,
    required this.round,
    required this.question,
    required this.seconds,
    required this.remaining,
    required this.restarted,
  });

  /// Lit la réponse du serveur.
  factory DuelRound.fromJson(Map<String, dynamic> j) => DuelRound(
    done: j['done'] as bool? ?? false,
    round: (j['round'] as num?)?.toInt() ?? 1,
    question: j['question'] as String? ?? '',
    seconds: (j['seconds'] as num?)?.toInt() ?? 60,
    remaining: (j['remaining'] as num?)?.toInt() ?? 60,
    restarted: j['restarted'] as bool? ?? false,
  );

  final bool done;
  final int round;
  final String question;
  final int seconds;
  final int remaining;
  final bool restarted;
}

/// Résultat d'une réplique (`POST .../duel/answer`).
class DuelAnswer {
  /// Construit un résultat.
  const DuelAnswer({required this.gained, required this.done});

  /// Lit la réponse du serveur.
  factory DuelAnswer.fromJson(Map<String, dynamic> j) =>
      DuelAnswer(gained: (j['gained'] as num?)?.toInt() ?? 0, done: j['done'] as bool? ?? false);

  final int gained;
  final bool done;
}

/// Verdict d'une phrase de « Qui a écrit ça ? » (`POST /hunts/{id}/answer`).
class HuntAnswer {
  /// Construit un verdict.
  const HuntAnswer({
    required this.correct,
    required this.late,
    required this.wasOriginal,
    required this.original,
    required this.state,
  });

  /// Lit la réponse du serveur.
  factory HuntAnswer.fromJson(Map<String, dynamic> j) => HuntAnswer(
    correct: j['correct'] as bool? ?? false,
    late: j['late'] as bool? ?? false,
    wasOriginal: j['was_original'] as bool? ?? false,
    original: j['original'] as String? ?? '',
    state: HuntState.fromJson(j['state'] as Map<String, dynamic>),
  );

  final bool correct;
  final bool late;
  final bool wasOriginal;
  final String original;
  final HuntState state;
}

/// Coffre de récompenses (`GET /assignments/{id}/reward`).
class Reward {
  /// Construit un coffre.
  const Reward({
    required this.ready,
    required this.duelXp,
    required this.huntXp,
    required this.bonus,
    required this.total,
    required this.user,
  });

  /// Lit la réponse du serveur.
  factory Reward.fromJson(Map<String, dynamic> j) => Reward(
    ready: j['ready'] as bool? ?? false,
    duelXp: (j['duel_xp'] as num?)?.toInt() ?? 0,
    huntXp: (j['hunt_xp'] as num?)?.toInt() ?? 0,
    bonus: (j['bonus'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    user: User.fromJson(j['user'] as Map<String, dynamic>),
  );

  final bool ready;
  final int duelXp;
  final int huntXp;
  final int bonus;
  final int total;
  final User user;
}
