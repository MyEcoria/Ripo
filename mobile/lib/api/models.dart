/// Modèles de l'API (même forme que frontend/src/api.ts).
library;

/// Utilisateur connecté.
class User {
  /// Construit un utilisateur.
  const User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.xp,
    required this.level,
    required this.xpInLevel,
    required this.xpPerLevel,
    required this.streak,
    required this.badges,
  });

  /// Lit un utilisateur depuis le JSON du serveur.
  factory User.fromJson(Map<String, dynamic> j) => User(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    email: j['email'] as String? ?? '',
    role: j['role'] as String? ?? 'student',
    xp: (j['xp'] as num?)?.toInt() ?? 0,
    level: (j['level'] as num?)?.toInt() ?? 1,
    xpInLevel: (j['xp_in_level'] as num?)?.toInt() ?? 0,
    xpPerLevel: (j['xp_per_level'] as num?)?.toInt() ?? 100,
    streak: (j['streak'] as num?)?.toInt() ?? 0,
    badges: ((j['badges'] as List?) ?? const []).cast<String>(),
  );

  final String id;
  final String name;
  final String email;
  final String role;
  final int xp;
  final int level;
  final int xpInLevel;
  final int xpPerLevel;
  final int streak;
  final List<String> badges;

  /// Vrai pour un compte professeur.
  bool get isTeacher => role == 'teacher';

  /// Prénom (premier mot du nom).
  String get firstName => name.split(' ').first;

  /// Version JSON (pour le cache local).
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role,
    'xp': xp,
    'level': level,
    'xp_in_level': xpInLevel,
    'xp_per_level': xpPerLevel,
    'streak': streak,
    'badges': badges,
  };
}

/// Devoir donné par un professeur.
class Assignment {
  /// Construit un devoir.
  const Assignment({
    required this.id,
    required this.className,
    required this.teacherName,
    required this.kind,
    required this.title,
    required this.instructions,
    required this.due,
    required this.duel,
    required this.hunt,
    required this.hasSubmission,
    required this.duelDone,
    required this.huntDone,
    this.answerMode = 'Au choix',
  });

  /// Lit un devoir depuis le JSON du serveur.
  factory Assignment.fromJson(Map<String, dynamic> j) => Assignment(
    id: j['id'] as String,
    className: j['class_name'] as String? ?? '',
    teacherName: j['teacher_name'] as String? ?? '',
    kind: j['kind'] as String? ?? '',
    title: j['title'] as String? ?? '',
    instructions: j['instructions'] as String? ?? '',
    due: j['due'] as String? ?? '',
    duel: j['duel'] as bool? ?? false,
    hunt: j['hunt'] as bool? ?? false,
    hasSubmission: j['has_submission'] as bool? ?? false,
    duelDone: j['duel_done'] as bool? ?? false,
    huntDone: j['hunt_done'] as bool? ?? false,
    answerMode: j['answer_mode'] as String? ?? 'Au choix',
  );

  final String id;
  final String className;
  final String teacherName;
  final String kind;
  final String title;
  final String instructions;

  /// Date d'échéance `AAAA-MM-JJ`.
  final String due;
  final bool duel;
  final bool hunt;
  final bool hasSubmission;
  final bool duelDone;
  final bool huntDone;

  /// « À l’écrit », « À l’oral » ou « Au choix » (réponses du duel).
  final String answerMode;
}

/// Avancement d'un devoir (`GET /assignments/{id}/status`).
class Status {
  /// Construit un statut.
  const Status({
    required this.assignment,
    required this.pages,
    required this.duelRoundsDone,
    required this.huntFinished,
    required this.huntWon,
  });

  /// Lit un statut depuis le JSON du serveur.
  factory Status.fromJson(Map<String, dynamic> j) => Status(
    assignment: Assignment.fromJson(j['assignment'] as Map<String, dynamic>),
    pages: (j['pages'] as num?)?.toInt() ?? 0,
    duelRoundsDone: (j['duel_rounds_done'] as num?)?.toInt() ?? 0,
    huntFinished: j['hunt_finished'] as bool? ?? false,
    huntWon: j['hunt_won'] as bool? ?? false,
  );

  final Assignment assignment;

  /// Nombre de pages de la copie envoyée (0 = pas encore de copie).
  final int pages;
  final int duelRoundsDone;
  final bool huntFinished;
  final bool huntWon;
}

/// Résultat d'une manche déjà jouée de « Qui a écrit ça ? ».
class HuntResult {
  /// Construit un résultat.
  const HuntResult({required this.correct, required this.late, this.ms});

  /// Lit un résultat depuis le JSON du serveur.
  factory HuntResult.fromJson(Map<String, dynamic> j) => HuntResult(
    correct: j['correct'] as bool? ?? false,
    late: j['late'] as bool? ?? false,
    ms: (j['ms'] as num?)?.toInt(),
  );

  final bool correct;
  final bool late;
  final int? ms;
}

/// État d'une partie « Qui a écrit ça ? » (`hunt_view` du backend).
class HuntState {
  /// Construit un état de partie.
  const HuntState({
    required this.id,
    required this.total,
    required this.answered,
    required this.score,
    required this.finished,
    required this.won,
    required this.xp,
    required this.bonus,
    required this.results,
  });

  /// Lit un état de partie depuis le JSON du serveur.
  factory HuntState.fromJson(Map<String, dynamic> j) => HuntState(
    id: j['id'] as String? ?? '',
    total: (j['total'] as num?)?.toInt() ?? 0,
    answered: (j['answered'] as num?)?.toInt() ?? 0,
    score: (j['score'] as num?)?.toInt() ?? 0,
    finished: j['finished'] as bool? ?? false,
    won: j['won'] as bool? ?? false,
    xp: (j['xp'] as num?)?.toInt() ?? 0,
    bonus: (j['bonus'] as num?)?.toInt() ?? 0,
    results: ((j['results'] as List?) ?? const [])
        .map((r) => HuntResult.fromJson(r as Map<String, dynamic>))
        .toList(),
  );

  final String id;
  final int total;
  final int answered;
  final int score;
  final bool finished;
  final bool won;
  final int xp;
  final int bonus;
  final List<HuntResult> results;
}

/// Manche en cours (`serve_next` du backend).
class HuntRound {
  /// Construit une manche.
  const HuntRound({required this.index, required this.total, required this.sentence, required this.seconds});

  /// Lit une manche depuis le JSON du serveur.
  factory HuntRound.fromJson(Map<String, dynamic> j) => HuntRound(
    index: (j['index'] as num?)?.toInt() ?? 1,
    total: (j['total'] as num?)?.toInt() ?? 0,
    sentence: j['sentence'] as String? ?? '',
    seconds: (j['seconds'] as num?)?.toInt() ?? 0,
  );

  final int index;
  final int total;
  final String sentence;
  final int seconds;
}

const _jours = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const _mois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// Met `AAAA-MM-JJ` en français (« vendredi 5 décembre »), ou '' si invalide.
String formatDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  return '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}';
}

/// Invitation d'un professeur à rejoindre une classe (`GET /invitations`).
class Invitation {
  /// Construit une invitation.
  const Invitation({
    required this.classId,
    required this.className,
    required this.subject,
    required this.teacherName,
    this.replaces,
  });

  /// Lit une invitation depuis le JSON du serveur.
  factory Invitation.fromJson(Map<String, dynamic> j) => Invitation(
    classId: j['id'] as String,
    className: j['name'] as String? ?? '',
    subject: j['subject'] as String? ?? '',
    teacherName: j['teacher_name'] as String? ?? '',
    replaces: j['replaces'] as String?,
  );

  final String classId;
  final String className;
  final String subject;
  final String teacherName;

  /// Classe de la même matière que l'élève quittera en acceptant.
  final String? replaces;
}
