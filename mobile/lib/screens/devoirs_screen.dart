import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/invitation_card.dart';
import '../widgets/neo_button.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import 'jeux_screen.dart';
import 'photos_screen.dart';
import 'recompenses_screen.dart';

/// Liste des devoirs de l'élève, niveau, XP et série.
class DevoirsScreen extends StatefulWidget {
  /// Crée l'écran des devoirs.
  const DevoirsScreen({super.key});

  @override
  State<DevoirsScreen> createState() => _DevoirsScreenState();
}

class _DevoirsScreenState extends State<DevoirsScreen> {
  List<Assignment>? _list;
  List<Invitation> _invitations = const [];
  String _error = '';
  String _notice = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final session = SessionScope.of(context);
    try {
      final results = await Future.wait([
        session.api.get('/assignments'),
        session.api.get('/invitations'),
        session.refresh(),
      ]);
      final list = (results[0] as List).map((a) => Assignment.fromJson(a as Map<String, dynamic>)).toList();
      final invitations = (results[1] as List)
          .map((i) => Invitation.fromJson(i as Map<String, dynamic>))
          .toList();
      if (mounted) {
        setState(() {
          _list = list;
          _invitations = invitations;
        });
      }
    } catch (e) {
      await session.handleError(e);
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Accepte ou refuse une invitation, puis recharge les devoirs.
  Future<void> _answer(Invitation i, {required bool accept}) async {
    final session = SessionScope.of(context);
    setState(() => _busy = true);
    try {
      final r = await session.api.post('/classes/${i.classId}/${accept ? 'accept' : 'decline'}');
      final left = accept ? (r as Map<String, dynamic>)['left'] as String? : null;
      _notice = !accept
          ? 'Invitation refusée.'
          : left == null
          ? 'Bienvenue dans la classe ${i.className} !'
          : 'Tu as quitté la classe $left pour la classe ${i.className}.';
      await _load();
    } catch (e) {
      await session.handleError(e);
      _notice = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Ouvre un écran puis recharge la liste au retour.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final user = session.user;
    final list = _list;
    return Scaffold(
      body: SafeArea(
        child: _error.isNotEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: ErrorText(_error))
            : user == null || list == null
            ? const LoadingView()
            : RefreshIndicator(onRefresh: _load, child: _content(user, list, session.logout)),
      ),
    );
  }

  Widget _content(User user, List<Assignment> list, VoidCallback logout) {
    final next = list.isEmpty ? null : list.first;
    final others = list.skip(1).toList();
    final classes = {for (final a in others) a.className};
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Défi puis réplique', style: Txt.heading),
            _Chip('Série : ${user.streak}'),
          ],
        ),
        const SizedBox(height: 16),
        XpCard(
          level: user.level,
          inLevel: user.xpInLevel,
          per: user.xpPerLevel,
          onTap: () => _open(const RecompensesScreen()),
        ),
        const SizedBox(height: 16),
        Row(
          spacing: 14,
          children: [
            const Ripo(),
            Expanded(
              child: Bubble(
                next == null
                    ? 'Aucun devoir pour l’instant. Profites-en !'
                    : 'Salut ${user.firstName} ! « ${next.kind} » pour ${formatDate(next.due)}. On s’entraîne ?',
              ),
            ),
          ],
        ),
        if (_notice.isNotEmpty) ...[
          const SizedBox(height: 16),
          Semantics(liveRegion: true, child: Text(_notice, style: Txt.body)),
        ],
        for (final i in _invitations) ...[
          const SizedBox(height: 16),
          InvitationCard(
            invitation: i,
            busy: _busy,
            onAccept: () => _answer(i, accept: true),
            onDecline: () => _answer(i, accept: false),
          ),
        ],
        const SizedBox(height: 20),
        const Text('Mes devoirs', style: Txt.title),
        const SizedBox(height: 12),
        if (next != null) _nextCard(next),
        for (final cn in classes) ...[
          const SizedBox(height: 20),
          Text(cn, style: Txt.heading),
          for (final a in others.where((a) => a.className == cn))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: NeoCard(
                onTap: () => _open(PhotosScreen(assignmentId: a.id)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      '${a.kind} · ${formatDate(a.due)}',
                      style: Txt.small.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(a.title, style: Txt.body),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 16),
        Center(child: LinkButton('Me déconnecter', onPressed: logout)),
      ],
    );
  }

  Widget _nextCard(Assignment a) => NeoCard(
    color: Palette.violet,
    radius: 22,
    shadow: true,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(
          '${a.teacherName} · ${a.kind} · ${formatDate(a.due)}',
          style: Txt.small.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        Text(a.title, style: Txt.heading.copyWith(color: Colors.white, fontSize: 21)),
        NeoButton(
          label: a.hasSubmission ? '1. Refaire ma copie' : '1. Photographier ma copie',
          onPressed: () => _open(PhotosScreen(assignmentId: a.id)),
        ),
        if (a.hasSubmission)
          NeoButton(
            label: '2. Jouer, quand je veux',
            color: Palette.yellow,
            big: true,
            shadow: false,
            onPressed: () => _open(JeuxScreen(assignmentId: a.id)),
          )
        else
          Text(
            'Les jeux se débloquent après l’envoi de ta copie.',
            style: Txt.small.copyWith(color: Colors.white),
          ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Palette.yellow,
      borderRadius: BorderRadius.circular(99),
      border: Border.fromBorderSide(neoBorder),
    ),
    child: Text(text, style: Txt.small.copyWith(fontWeight: FontWeight.w700)),
  );
}
