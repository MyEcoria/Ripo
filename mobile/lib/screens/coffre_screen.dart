import 'package:material_ui/material_ui.dart';

import '../api/game_models.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/game_parts.dart';
import '../widgets/neo_button.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import 'recompenses_screen.dart';

/// Coffre : récompenses d'un devoir une fois les deux jeux terminés.
class CoffreScreen extends StatefulWidget {
  /// Crée le coffre du devoir `assignmentId`.
  const CoffreScreen({super.key, required this.assignmentId});

  final String assignmentId;

  @override
  State<CoffreScreen> createState() => _CoffreScreenState();
}

class _CoffreScreenState extends State<CoffreScreen> {
  Reward? _reward;
  bool _open = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final session = SessionScope.of(context);
    try {
      final res = await session.api.get('/assignments/${widget.assignmentId}/reward');
      final reward = Reward.fromJson(res as Map<String, dynamic>);
      if (mounted) setState(() => _reward = reward);
    } catch (e) {
      await session.handleError(e);
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _reward;
    if (r == null) return GameLoading(error: _error);
    if (!r.ready) return _closed();
    return GamePage(light: true, child: _open ? _opened(r) : _chest());
  }

  Widget _closed() => GamePage(
    child: ListView(
      children: [
        const Text('Ton coffre est encore fermé', style: Txt.title),
        const SizedBox(height: 8),
        const Text('Termine les deux jeux pour l’ouvrir.', style: Txt.body),
        const SizedBox(height: 16),
        NeoButton.primary(label: 'Retour à la salle de jeux', onPressed: () => Navigator.pop(context)),
      ],
    ),
  );

  Widget _chest() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 22,
    children: [
      Text(
        'Ton coffre est prêt !',
        textAlign: TextAlign.center,
        style: Txt.title.copyWith(color: Colors.white, fontSize: 34),
      ),
      const Center(
        child: ExcludeSemantics(
          child: CustomPaint(size: Size(190, 160), painter: _ChestPainter()),
        ),
      ),
      NeoButton.primary(label: 'Ouvrir le coffre', onPressed: () => setState(() => _open = true)),
    ],
  );

  Widget _opened(Reward r) => ListView(
    children: [
      Column(
        spacing: 14,
        children: [
          Container(
            width: 130,
            height: 130,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Palette.blue,
              shape: BoxShape.circle,
              border: Border.fromBorderSide(neoBorder),
            ),
            child: const Ripo(mood: Mood.win, size: 112),
          ),
          Text('+ ${r.total} XP', style: Txt.title.copyWith(color: Colors.white, fontSize: 40)),
          Text('Niveau ${r.user.level}', style: Txt.heading.copyWith(color: Colors.white)),
          _breakdown(r),
          if (r.user.badges.isNotEmpty) _badges(r),
          NeoButton.primary(
            label: 'Voir mes récompenses',
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RecompensesScreen())),
          ),
          SizedBox(
            width: double.infinity,
            child: NeoButton(
              label: 'Retour à mes devoirs',
              onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _breakdown(Reward r) => NeoCard(
    child: Column(
      spacing: 10,
      children: [
        _line('Duel : 2 manches', r.duelXp),
        _line('Qui a écrit ça ?', r.huntXp),
        _line('Bonus sans faute', r.bonus),
      ],
    ),
  );

  Widget _line(String label, int xp) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: Txt.small),
      Text('+ $xp XP', style: Txt.body),
    ],
  );

  Widget _badges(Reward r) => NeoCard(
    color: Palette.yellow,
    radius: 18,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Mes badges', style: Txt.small),
        Text(r.user.badges.join(' · '), style: Txt.heading),
      ],
    ),
  );
}

/// Coffre jaune dessiné à la main (190 x 160).
class _ChestPainter extends CustomPainter {
  const _ChestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    void shape(Path p, Color fill) {
      canvas.drawPath(p, Paint()..color = fill);
      canvas.drawPath(
        p,
        Paint()
          ..color = Palette.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    shape(
      Path()
        ..moveTo(15, 70)
        ..quadraticBezierTo(15, 18, 95, 18)
        ..quadraticBezierTo(175, 18, 175, 70)
        ..close(),
      Palette.yellow,
    );
    shape(
      Path()..addRRect(RRect.fromLTRBR(15, 70, 175, 146, const Radius.circular(8))),
      const Color(0xFFFFB02E),
    );
    shape(Path()..addRRect(RRect.fromLTRBR(80, 56, 110, 96, const Radius.circular(6))), Colors.white);
  }

  @override
  bool shouldRepaint(_ChestPainter old) => false;
}
