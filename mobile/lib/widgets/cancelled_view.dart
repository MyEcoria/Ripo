import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'neo_button.dart';
import 'ripo.dart';

/// Écran « Test annulé » : l'élève a quitté l'appli pendant un test et doit le refaire.
class CancelledView extends StatelessWidget {
  /// Crée l'écran ; `onRestart` relance le test, `onBack` revient à la salle de jeux.
  const CancelledView({super.key, required this.onRestart, required this.onBack});

  final VoidCallback onRestart;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Center(child: Ripo(mood: Mood.oops, size: 116)),
          Text('Test annulé', textAlign: TextAlign.center, style: Txt.title.copyWith(fontSize: 34)),
          const Text(
            'Tu as quitté l’application pendant le test : il est annulé. '
            'Tu dois le recommencer depuis le début.',
            textAlign: TextAlign.center,
            style: Txt.body,
          ),
          NeoButton.primary(label: 'Recommencer', onPressed: onRestart),
          NeoButton(label: 'Retour à la salle de jeux', onPressed: onBack),
        ],
      ),
    ),
  );
}
