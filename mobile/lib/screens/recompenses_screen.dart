import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';
import '../widgets/top_bar.dart';

/// Badge à gagner : nom et façon de l'obtenir.
class BadgeInfo {
  /// Crée une entrée du catalogue.
  const BadgeInfo(this.name, this.how);

  final String name;
  final String how;
}

/// Catalogue des badges (même liste que le site).
const badgeCatalogue = [
  BadgeInfo('Duelliste', 'Tenir les 2 manches'),
  BadgeInfo('Œil de lynx', 'Reconnaître 2 phrases sur 3 à « Qui a écrit ça ? »'),
  BadgeInfo('Régulier', '4 devoirs d’affilée'),
  BadgeInfo('Orateur', '3 répliques à l’oral'),
  BadgeInfo('Éclair', 'Répliquer en moins de 30 s'),
  BadgeInfo('Légende', '10 devoirs d’affilée'),
];

/// Niveau, XP manquants et badges de l'élève.
class RecompensesScreen extends StatefulWidget {
  /// Crée l'écran des récompenses.
  const RecompensesScreen({super.key});

  @override
  State<RecompensesScreen> createState() => _RecompensesScreenState();
}

class _RecompensesScreenState extends State<RecompensesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => SessionScope.of(context).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user;
    if (user == null) return const Scaffold(body: LoadingView());
    final gained = badgeCatalogue.where((b) => user.badges.contains(b.name)).length;
    final s = gained > 1 ? 's' : '';
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const TopBar(title: 'Mes récompenses'),
            const SizedBox(height: 12),
            NeoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Niveau ${user.level}', style: Txt.body),
                      Text('${user.xpInLevel} / ${user.xpPerLevel} XP', style: Txt.body),
                    ],
                  ),
                  ProgressBar(value: user.xpInLevel, max: user.xpPerLevel),
                  Text('Encore ${user.xpPerLevel - user.xpInLevel} XP', style: Txt.small),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < badgeCatalogue.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      for (final b in badgeCatalogue.skip(i).take(2))
                        Expanded(child: _Tile(b, user.badges.contains(b.name))),
                    ],
                  ),
                ),
              ),
            Row(
              spacing: 14,
              children: [
                const Ripo(mood: Mood.win, size: 84),
                Expanded(child: Bubble('$gained badge$s gagné$s. Le niveau ${user.level + 1} t’attend !')),
              ],
            ),
            const SizedBox(height: 16),
            NeoCard(
              color: Palette.violet,
              radius: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Au niveau ${user.level + 1}',
                    style: Txt.small.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Un nouveau thème de couleurs',
                    style: Txt.heading.copyWith(color: Colors.white, fontSize: 20),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.badge, this.gained);

  final BadgeInfo badge;
  final bool gained;

  @override
  Widget build(BuildContext context) => NeoCard(
    color: gained ? Palette.yellow : Palette.lavender,
    radius: 18,
    padding: const EdgeInsets.all(14),
    child: Opacity(
      opacity: gained ? 1 : 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            gained ? 'Gagné' : 'À débloquer',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          Text(badge.name, style: Txt.heading.copyWith(fontSize: 18)),
          Text(badge.how, style: const TextStyle(fontSize: 13, height: 1.35)),
        ],
      ),
    ),
  );
}
