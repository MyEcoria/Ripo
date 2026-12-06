import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/game_models.dart';
import '../api/models.dart';
import '../app_scope.dart';
import '../games/test_guard.dart';
import '../presence/presence.dart';
import '../theme.dart';
import '../widgets/cancelled_view.dart';
import '../widgets/feedback.dart';
import '../widgets/game_parts.dart';
import '../widgets/neo_button.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import 'coffre_screen.dart';

/// Durée d'une phrase, en secondes.
const huntSeconds = 10;

enum _Phase { load, intro, play, feedback, end, cancelled }

/// « Qui a écrit ça ? » : dire en 10 s si la phrase vient de la copie de l'élève.
class ChasseScreen extends StatefulWidget {
  /// Crée le jeu du devoir `assignmentId` ; `presence` est injectable pour les tests.
  const ChasseScreen({super.key, required this.assignmentId, this.presence, this.now = DateTime.now});

  final String assignmentId;
  final PresenceTracker? presence;

  /// Horloge (injectable pour les tests).
  final DateTime Function() now;

  @override
  State<ChasseScreen> createState() => _ChasseScreenState();
}

class _ChasseScreenState extends State<ChasseScreen> {
  late final PresenceTracker _presence = widget.presence ?? PresenceTracker();
  _Phase _phase = _Phase.load;
  HuntState? _state;
  HuntRound? _round;
  HuntAnswer? _result;
  int _left = huntSeconds;
  bool _sending = false;

  /// Réponse choisie pendant l'envoi : son bouton affiche une roue.
  bool? _choice;

  /// Phrase suivante demandée (« Commencer », « Phrase suivante ») : roue, appuis ignorés.
  bool _loadingNext = false;
  bool _sent = false;
  bool _duelDone = false;
  String _error = '';
  DateTime _deadline = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _timer;
  ApiClient? _api;
  AbandonRequest? _abandon;
  late final TestGuard _guard;

  String get _base => '/assignments/${widget.assignmentId}';

  @override
  void initState() {
    super.initState();
    _guard = TestGuard(onLeave: _leave, onResume: () => _abandon?.retry());
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  @override
  void dispose() {
    // Retour arrière pendant le test : il est annulé aussi.
    if (_guard.active) _abandonHunt();
    _guard.dispose();
    _timer?.cancel();
    _presence.dispose();
    super.dispose();
  }

  /// Envoie l'annulation du jeu en cours, sans attendre la réponse.
  void _abandonHunt() {
    final api = _api;
    final id = _state?.id;
    if (api == null || id == null) return;
    _abandon = AbandonRequest(api, '/hunts/$id/abandon')..send();
  }

  /// L'élève a quitté l'appli : tout s'arrête et le test est annulé.
  void _leave() {
    _timer?.cancel();
    _presence.stop();
    _abandonHunt();
    if (mounted) setState(() => _phase = _Phase.cancelled);
  }

  void _restart() {
    setState(() {
      _phase = _Phase.load;
      _error = '';
    });
    _init();
  }

  Future<void> _fail(Object e) async {
    await SessionScope.of(context).handleError(e);
    if (mounted) setState(() => _error = e.toString());
  }

  Future<void> _init() async {
    final api = _api = SessionScope.of(context).api;
    unawaited(_loadDuelDone());
    try {
      final s = HuntState.fromJson(await api.post('$_base/hunt/start') as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _state = s);
      if (s.finished) {
        _guard.active = false;
        setState(() => _phase = _Phase.end);
      } else if (s.answered > 0) {
        await _nextRound(s.id);
      } else {
        setState(() => _phase = _Phase.intro);
      }
    } catch (e) {
      await _fail(e);
    }
  }

  Future<void> _loadDuelDone() async {
    final session = SessionScope.of(context);
    try {
      final st = Status.fromJson(await session.api.get('$_base/status') as Map<String, dynamic>);
      if (mounted) setState(() => _duelDone = !st.assignment.duel || st.duelRoundsDone >= 2);
    } catch (_) {
      // Sans cette info, on n'affiche simplement pas le bouton du coffre.
    }
  }

  Future<void> _nextRound(String huntId) async {
    if (_loadingNext) return;
    setState(() {
      _error = '';
      _loadingNext = true;
    });
    _guard.active = true;
    try {
      final api = SessionScope.of(context).api;
      final r = HuntRound.fromJson(await api.post('/hunts/$huntId/next') as Map<String, dynamic>);
      if (!mounted || _phase == _Phase.cancelled) return;
      _deadline = widget.now().add(Duration(seconds: r.seconds));
      _sent = false;
      _presence.start();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
      setState(() {
        _round = r;
        _left = r.seconds;
        _sending = false;
        _phase = _Phase.play;
      });
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) setState(() => _loadingNext = false);
    }
  }

  void _tick() {
    final ms = _deadline.difference(widget.now()).inMilliseconds;
    final secs = ms <= 0 ? 0 : (ms / 1000).ceil();
    if (secs != _left) setState(() => _left = secs);
    if (secs == 0) _answer(null);
  }

  /// Envoie la réponse (`null` = temps écoulé) avec le résumé des capteurs.
  Future<void> _answer(bool? mine) async {
    final s = _state;
    if (s == null || _sent) return;
    _sent = true;
    setState(() {
      _sending = true;
      _choice = mine;
    });
    final api = SessionScope.of(context).api;
    try {
      final body = {'mine': mine, 'presence': _presence.report().toJson()};
      final r = HuntAnswer.fromJson(await api.post('/hunts/${s.id}/answer', body) as Map<String, dynamic>);
      if (!mounted || _phase == _Phase.cancelled) return;
      _timer?.cancel();
      _presence.stop();
      if (r.state.finished) _guard.active = false;
      setState(() {
        _result = r;
        _state = r.state;
        _phase = _Phase.feedback;
      });
    } catch (e) {
      _sent = false;
      await _fail(e);
    }
    if (mounted && _phase != _Phase.cancelled) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    return switch (_phase) {
      _Phase.load => GameLoading(error: _error, text: 'Ripo prépare tes phrases… (quelques secondes)'),
      _Phase.intro when s != null => _page(_intro(s)),
      _Phase.play when _round != null => _play(_round!),
      _Phase.cancelled => _page(CancelledView(onRestart: _restart, onBack: () => Navigator.pop(context))),
      _Phase.feedback when _result != null && s != null => _page(
        _feedback(_result!, s),
        chip: '${s.score} / ${s.total}',
      ),
      _ when s != null => _page(_end(s)),
      _ => const GameLoading(),
    };
  }

  Widget _page(Widget child, {String chip = ''}) =>
      GamePage(trailing: chip.isEmpty ? null : Pill(chip), child: child);

  Widget _centered(List<Widget> children) => Center(
    child: SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: children),
    ),
  );

  Widget _intro(HuntState s) => _centered([
    const Text('Qui a écrit ça ?', textAlign: TextAlign.center, style: Txt.title),
    const Center(child: Ripo(mood: Mood.think, size: 116)),
    const NeoCard(
      radius: 18,
      child: Text(
        'Je te montre des phrases. Certaines viennent de ta copie, d’autres sont des imitations. '
        'Tu as 10 secondes pour dire si c’est la tienne. Garde ton téléphone en main.',
        style: Txt.body,
      ),
    ),
    Center(child: Pill('${s.total} phrases à juger')),
    ErrorText(_error),
    NeoButton.primary(label: 'Commencer', onPressed: () => _nextRound(s.id), loading: _loadingNext),
  ]);

  Widget _play(HuntRound r) => GamePage(
    title: 'Phrase ${r.index} sur ${r.total}',
    trailing: TimerChip('$_left s'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TimeBar(_left / huntSeconds),
        Expanded(child: _playBody(r)),
      ],
    ),
  );

  Widget _playBody(HuntRound r) => Center(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          PresenceBanner(_presence.warning),
          NeoCard(
            color: Palette.blue,
            radius: 22,
            shadow: true,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                const Text('Est-ce ta phrase ?', style: Txt.small),
                Text('« ${r.sentence} »', style: Txt.title.copyWith(fontSize: 24, height: 1.3)),
              ],
            ),
          ),
          ErrorText(_error),
          NeoButton.primary(
            label: 'C’est ma phrase',
            onPressed: _sending ? null : () => _answer(true),
            loading: _sending && _choice == true,
          ),
          NeoButton(
            label: 'Ce n’est pas la mienne',
            onPressed: _sending ? null : () => _answer(false),
            loading: _sending && _choice == false,
          ),
          if (_sending && _choice == null)
            const Text('Temps écoulé, envoi…', textAlign: TextAlign.center, style: Txt.small),
        ],
      ),
    ),
  );

  Widget _feedback(HuntAnswer r, HuntState s) {
    final verdict = r.late
        ? 'Trop tard !'
        : r.correct
        ? 'Bien vu !'
        : 'Raté !';
    return _centered([
      Center(child: Ripo(mood: r.correct ? Mood.win : Mood.oops, size: 116)),
      Text(verdict, textAlign: TextAlign.center, style: Txt.title.copyWith(fontSize: 34)),
      Text(
        r.wasOriginal ? 'C’était bien ta phrase.' : 'Ce n’était pas ta phrase.',
        textAlign: TextAlign.center,
        style: Txt.body,
      ),
      if (!r.wasOriginal)
        NeoCard(radius: 16, child: Text('Ta vraie phrase : « ${r.original} »', style: Txt.body)),
      NeoButton.primary(
        label: s.finished ? 'Voir mon score' : 'Phrase suivante',
        onPressed: () => s.finished ? setState(() => _phase = _Phase.end) : _nextRound(s.id),
        loading: _loadingNext,
      ),
      ErrorText(_error),
    ]);
  }

  Widget _end(HuntState s) => _centered([
    Center(child: Ripo(mood: s.won ? Mood.win : Mood.happy, size: 130)),
    Text(
      '${s.score} / ${s.total} phrases reconnues',
      textAlign: TextAlign.center,
      style: Txt.title.copyWith(fontSize: 34),
    ),
    Text(
      s.won ? 'Tu connais bien ta copie : badge Œil de lynx !' : 'Ce sera pour une prochaine fois.',
      textAlign: TextAlign.center,
      style: Txt.body,
    ),
    Center(child: Pill('+ ${s.xp} XP')),
    if (_duelDone)
      NeoButton.primary(
        label: 'Ouvrir mon coffre',
        onPressed: () => Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(builder: (_) => CoffreScreen(assignmentId: widget.assignmentId)),
        ),
      ),
    NeoButton(
      label: 'Retour à la salle de jeux',
      color: _duelDone ? Colors.white : Palette.yellow,
      big: !_duelDone,
      onPressed: () => Navigator.pop(context),
    ),
  ]);
}
