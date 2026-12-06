import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/game_models.dart';
import '../api/models.dart';
import '../app_scope.dart';
import '../games/test_guard.dart';
import '../presence/presence.dart';
import '../speech/dictation.dart';
import '../theme.dart';
import '../widgets/cancelled_view.dart';
import '../widgets/feedback.dart';
import '../widgets/game_parts.dart';
import '../widgets/neo_button.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import 'chasse_screen.dart';

enum _Phase { load, wait, play, done, cancelled }

/// Le duel : deux manches chronométrées (défi puis réplique), à l'écrit ou à l'oral.
class DuelScreen extends StatefulWidget {
  /// Crée le duel du devoir `assignmentId` ; capteurs et dictée sont injectables pour les tests.
  const DuelScreen({
    super.key,
    required this.assignmentId,
    this.presence,
    this.dictation,
    this.now = DateTime.now,
  });

  final String assignmentId;
  final PresenceTracker? presence;

  /// Horloge (injectable pour les tests).
  final DateTime Function() now;
  final Dictation? dictation;

  @override
  State<DuelScreen> createState() => _DuelScreenState();
}

class _DuelScreenState extends State<DuelScreen> {
  late final PresenceTracker _presence = widget.presence ?? PresenceTracker();
  late final Dictation _dictation = widget.dictation ?? DeviceDictation();
  final _text = TextEditingController();
  _Phase _phase = _Phase.load;
  bool _oral = false;
  bool _listening = false;

  /// Requête du bouton principal en cours (« Lancer la manche », « Envoyer ma réplique ») :
  /// le bouton affiche une roue et un second appui est ignoré.
  bool _busy = false;
  String _allowed = 'Au choix';
  String _kind = '';
  String _title = '';
  String _question = '';
  String _message = '';
  String _error = '';
  int _round = 1;
  int _total = 60;
  int _left = 60;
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
    if (_guard.active) _abandonDuel();
    _guard.dispose();
    _timer?.cancel();
    _presence.dispose();
    _text.dispose();
    if (_listening) _dictation.stop();
    super.dispose();
  }

  /// Envoie l'annulation du duel en cours, sans attendre la réponse.
  void _abandonDuel() {
    final api = _api;
    if (api == null) return;
    _abandon = AbandonRequest(api, '$_base/duel/abandon')..send();
  }

  /// L'élève a quitté l'appli : tout s'arrête et le test est annulé.
  void _leave() {
    _timer?.cancel();
    _presence.stop();
    if (_listening) _dictation.stop();
    _abandonDuel();
    if (mounted) {
      setState(() {
        _listening = false;
        _phase = _Phase.cancelled;
      });
    }
  }

  void _restart() {
    _text.clear();
    setState(() {
      _phase = _Phase.load;
      _message = _error = '';
    });
    _init();
  }

  Future<void> _fail(Object e) async {
    await SessionScope.of(context).handleError(e);
    if (mounted) setState(() => _error = e.toString());
  }

  Future<void> _init() async {
    final session = SessionScope.of(context);
    _api = session.api;
    try {
      final st = Status.fromJson(await session.api.get('$_base/status') as Map<String, dynamic>);
      if (!mounted) return;
      // Entre les deux manches, le test est déjà en cours.
      _guard.active = st.duelRoundsDone == 1;
      setState(() {
        _allowed = st.assignment.answerMode;
        _kind = st.assignment.kind;
        _title = st.assignment.title;
        _oral = _allowed == 'À l’oral';
        _phase = st.duelRoundsDone >= 2 ? _Phase.done : _Phase.wait;
        _round = st.duelRoundsDone + 1;
      });
    } catch (e) {
      await _fail(e);
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _error = '';
      _busy = true;
    });
    try {
      final api = SessionScope.of(context).api;
      // La permission micro se demande avant la mesure, pas pendant la manche.
      if (_oral || _allowed == 'Au choix') await _dictation.prepare();
      if (!mounted) return;
      final r = DuelRound.fromJson(await api.post('$_base/duel/start') as Map<String, dynamic>);
      if (!mounted) return;
      if (r.done) {
        _guard.active = false;
        return setState(() => _phase = _Phase.done);
      }
      _guard.active = true;
      _deadline = widget.now().add(Duration(seconds: r.remaining));
      _text.clear();
      _presence.start();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      setState(() {
        _round = r.round;
        _question = r.question;
        _total = r.seconds;
        _left = r.remaining;
        _message = r.restarted ? 'Tu avais quitté la manche : voici une nouvelle question.' : '';
        _phase = _Phase.play;
      });
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _tick() {
    final ms = _deadline.difference(widget.now()).inMilliseconds;
    setState(() => _left = ms <= 0 ? 0 : (ms / 1000).ceil());
  }

  Future<void> _toggleMic() async {
    if (_listening) return _dictation.stop();
    final ok = await _dictation.start(
      onWords: (w) => setState(() => _text.text = '${_text.text} $w'.trim()),
      onEnd: () {
        if (mounted) setState(() => _listening = false);
      },
    );
    if (!mounted) return;
    setState(() {
      _listening = ok;
      _message = ok ? '' : 'La dictée n’est pas disponible : écris ta réplique.';
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    if (_text.text.trim().isEmpty) {
      return setState(
        () => _message = _oral
            ? 'Enregistre ta réplique avant d’envoyer.'
            : 'Écris ta réplique avant d’envoyer.',
      );
    }
    setState(() {
      _busy = true;
      _message = '';
    });
    if (_listening) await _dictation.stop();
    if (!mounted) return;
    try {
      final api = SessionScope.of(context).api;
      final body = {'answer': _text.text, 'presence': _presence.report().toJson()};
      final r = DuelAnswer.fromJson(await api.post('$_base/duel/answer', body) as Map<String, dynamic>);
      if (!mounted || _phase == _Phase.cancelled) return;
      _timer?.cancel();
      _presence.stop();
      if (r.done) _guard.active = false;
      setState(() {
        if (r.done) {
          _phase = _Phase.done;
        } else {
          _round++;
          _phase = _Phase.wait;
        }
      });
    } catch (e) {
      await SessionScope.of(context).handleError(e);
      if (mounted) setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _clock {
    final shown = _phase == _Phase.play ? _left : _total;
    return '${shown ~/ 60}:${(shown % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _Phase.load) return GameLoading(error: _error);
    if (_phase == _Phase.cancelled) {
      return GamePage(
        child: CancelledView(onRestart: _restart, onBack: () => Navigator.pop(context)),
      );
    }
    final done = _phase == _Phase.done;
    return GamePage(
      title: done ? 'Défi terminé' : 'Manche $_round sur 2',
      trailing: TimerChip(_clock),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TimeBar(_phase == _Phase.play ? _left / _total : 1),
          const SizedBox(height: 8),
          Expanded(
            child: switch (_phase) {
              _Phase.wait => _wait(),
              _Phase.play => _play(),
              _ => _done(),
            },
          ),
        ],
      ),
    );
  }

  Widget _centered(List<Widget> children) => Center(
    child: SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: children),
    ),
  );

  Widget _wait() => _centered([
    NeoCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ton devoir · $_kind', style: Txt.small),
          Text(_title, style: Txt.body),
        ],
      ),
    ),
    const Center(child: Ripo(mood: Mood.duel, size: 116)),
    Text(
      _round == 1 ? 'Prêt pour le duel ?' : '+ 50 XP ! La contre-attaque arrive',
      textAlign: TextAlign.center,
      style: Txt.title.copyWith(fontSize: 34),
    ),
    const Text(
      'La question apparaît au départ du chrono. Réponds avec tes mots, ton téléphone en main.',
      textAlign: TextAlign.center,
      style: Txt.body,
    ),
    const Center(child: Pill('+ 50 XP à gagner')),
    ErrorText(_error),
    NeoButton.primary(label: 'Lancer la manche', onPressed: _start, loading: _busy),
  ]);

  Widget _play() => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        PresenceBanner(_presence.warning),
        NeoCard(
          color: Palette.blue,
          radius: 22,
          shadow: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(_round == 1 ? 'Le défi, sur ta copie' : 'La contre-attaque', style: Txt.small),
              Text(_question, style: Txt.heading.copyWith(height: 1.25)),
            ],
          ),
        ),
        if (_allowed == 'Au choix') _tabs(),
        _oral ? _micCard() : _field(),
        ErrorText(_message.isNotEmpty ? _message : (_left == 0 ? 'Temps écoulé, envoie ce que tu as.' : '')),
        NeoButton.primary(label: 'Envoyer ma réplique', onPressed: _send, loading: _busy),
      ],
    ),
  );

  Widget _tabs() => Row(
    spacing: 10,
    children: [
      Expanded(child: _tab('À l’écrit', !_oral, () => setState(() => _oral = false))),
      Expanded(child: _tab('À l’oral', _oral, () => setState(() => _oral = true))),
    ],
  );

  Widget _tab(String label, bool on, VoidCallback onTap) =>
      NeoButton(label: label, color: on ? Palette.yellow : Colors.white, shadow: false, onPressed: onTap);

  Widget _field() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      const Text('Ta réplique', style: Txt.body),
      TextField(
        controller: _text,
        minLines: 5,
        maxLines: 8,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 16, height: 1.45),
        decoration: const InputDecoration(hintText: 'Écris avec tes mots.'),
        onChanged: (_) => setState(() => _message = ''),
      ),
    ],
  );

  Widget _micCard() {
    final text = _text.text;
    final hint = _listening
        ? 'Je t’écoute… touche pour arrêter'
        : text.isNotEmpty
        ? 'Réponse enregistrée. Tu peux l’envoyer.'
        : 'Touche le micro et explique à voix haute';
    return NeoCard(
      radius: 16,
      child: Column(
        spacing: 14,
        children: [
          Semantics(
            button: true,
            label: _listening ? 'Arrêter l’enregistrement' : 'Commencer à parler',
            child: GestureDetector(
              onTap: _toggleMic,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: _listening ? Palette.pink : Palette.yellow,
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(neoBorder),
                  boxShadow: neoShadow(),
                ),
                child: const Icon(Icons.mic, size: 44, color: Palette.ink),
              ),
            ),
          ),
          Text(hint, textAlign: TextAlign.center, style: Txt.body),
          if (text.isNotEmpty) Text('« $text »', textAlign: TextAlign.center, style: Txt.small),
        ],
      ),
    );
  }

  Widget _done() => _centered([
    const Center(child: Ripo(mood: Mood.win, size: 130)),
    Text('Duel remporté !', textAlign: TextAlign.center, style: Txt.title.copyWith(fontSize: 34)),
    const Text(
      'Tu as tenu les deux manches : + 100 XP et le badge Duelliste.',
      textAlign: TextAlign.center,
      style: Txt.body,
    ),
    NeoButton.primary(
      label: 'Enchaîner avec « Qui a écrit ça ? »',
      onPressed: () => Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => ChasseScreen(assignmentId: widget.assignmentId)),
      ),
    ),
    NeoButton(label: 'Plus tard : salle de jeux', onPressed: () => Navigator.pop(context)),
  ]);
}
