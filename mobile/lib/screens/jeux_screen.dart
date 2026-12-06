import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/game_parts.dart';
import '../widgets/neo_button.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import 'chasse_screen.dart';
import 'coffre_screen.dart';
import 'duel_screen.dart';
import 'photos_screen.dart';

/// Salle de jeux d'un devoir : duel, « Qui a écrit ça ? » et coffre.
class JeuxScreen extends StatefulWidget {
  /// Crée la salle de jeux du devoir `assignmentId`.
  const JeuxScreen({super.key, required this.assignmentId});

  final String assignmentId;

  @override
  State<JeuxScreen> createState() => _JeuxScreenState();
}

class _JeuxScreenState extends State<JeuxScreen> {
  Status? _status;
  String _error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final session = SessionScope.of(context);
    try {
      final res = await session.api.get('/assignments/${widget.assignmentId}/status');
      final st = Status.fromJson(res as Map<String, dynamic>);
      if (mounted) setState(() => _status = st);
    } catch (e) {
      await session.handleError(e);
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Ouvre un écran puis recharge l'avancement au retour.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    final user = SessionScope.of(context).user;
    if (st == null || user == null) return GameLoading(error: _error);
    if (st.pages == 0) return _needCopy();
    return GamePage(
      title: 'Salle de jeux',
      trailing: const Ripo(mood: Mood.duel, size: 56),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          _assignmentCard(st.assignment),
          const SizedBox(height: 12),
          XpCard(level: user.level, inLevel: user.xpInLevel, per: user.xpPerLevel),
          if (st.assignment.duel) ...[const SizedBox(height: 16), _duelCard(st)],
          if (st.assignment.hunt) ...[const SizedBox(height: 16), _huntCard(st)],
          const SizedBox(height: 16),
          _chestButton(st),
        ],
      ),
    );
  }

  Widget _needCopy() => GamePage(
    child: ListView(
      children: [
        const Text('Envoie d’abord ta copie', style: Txt.title),
        const SizedBox(height: 16),
        NeoButton.primary(
          label: 'Photographier ma copie',
          onPressed: () => _open(PhotosScreen(assignmentId: widget.assignmentId)),
        ),
      ],
    ),
  );

  Widget _assignmentCard(Assignment a) => NeoCard(
    radius: 18,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text('Ton devoir · ${a.kind} · ${formatDate(a.due)}', style: Txt.small),
        Text(a.title, style: Txt.body.copyWith(fontSize: 17)),
        const Text('Choisis ton jeu et joue quand tu veux, dans l’ordre que tu veux.', style: Txt.small),
      ],
    ),
  );

  Widget _duelCard(Status st) {
    final label = st.duelRoundsDone >= 2
        ? 'Duel terminé'
        : st.duelRoundsDone == 1
        ? 'Reprendre le duel'
        : 'Entrer dans le duel';
    return _gameCard(
      color: Palette.blue,
      title: 'Le duel : défi puis réplique',
      text: 'Deux manches chronométrées sur ta copie. Les questions restent cachées jusqu’au départ.',
      pill: 'Jusqu’à 100 XP · badge Duelliste',
      label: label,
      screen: DuelScreen(assignmentId: widget.assignmentId),
    );
  }

  Widget _huntCard(Status st) => _gameCard(
    color: Palette.pink,
    title: 'Qui a écrit ça ?',
    text: 'Une phrase de ta copie, ou une imitation ? 10 secondes pour trancher.',
    pill: 'Jusqu’à 100 XP · badge Œil de lynx',
    label: st.huntFinished ? 'Partie terminée' : 'Jouer',
    screen: ChasseScreen(assignmentId: widget.assignmentId),
  );

  Widget _gameCard({
    required Color color,
    required String title,
    required String text,
    required String pill,
    required String label,
    required Widget screen,
  }) => NeoCard(
    color: color,
    radius: 22,
    shadow: true,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(title, style: Txt.heading),
        Text(text, style: Txt.small),
        Align(alignment: Alignment.centerLeft, child: Pill(pill)),
        NeoButton(label: label, onPressed: () => _open(screen)),
      ],
    ),
  );

  Widget _chestButton(Status st) {
    final a = st.assignment;
    final allDone = (!a.duel || st.duelRoundsDone >= 2) && (!a.hunt || st.huntFinished);
    return Opacity(
      opacity: allDone ? 1 : 0.7,
      child: NeoButton.primary(
        label: allDone ? 'Mon coffre' : 'Mon coffre (après les 2 jeux)',
        onPressed: () => _open(CoffreScreen(assignmentId: widget.assignmentId)),
      ),
    );
  }
}
