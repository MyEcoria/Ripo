import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../theme.dart';
import 'neo_button.dart';
import 'neo_card.dart';

/// Carte d'une invitation à rejoindre une classe, avec « Accepter » et « Refuser ».
///
/// Si l'élève est déjà dans une classe de la même matière, « Accepter » demande
/// d'abord confirmation : il quittera cette classe.
class InvitationCard extends StatelessWidget {
  /// Crée la carte.
  const InvitationCard({
    super.key,
    required this.invitation,
    required this.onAccept,
    required this.onDecline,
    this.busy = false,
  });

  final Invitation invitation;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  /// Une réponse est en cours d'envoi : boutons désactivés.
  final bool busy;

  Future<void> _accept(BuildContext context) async {
    final old = invitation.replaces;
    if (old == null) return onAccept();
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Changer de classe ?'),
        content: Text(
          'Tu es dans la classe $old en ${invitation.subject.toLowerCase()}. '
          'En acceptant, tu la quittes pour la classe ${invitation.className} : '
          'tu ne verras plus ses devoirs. Ton professeur actuel le verra.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Changer de classe')),
        ],
      ),
    );
    if (yes == true) onAccept();
  }

  @override
  Widget build(BuildContext context) {
    final i = invitation;
    return NeoCard(
      color: Palette.yellow,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text('Invitation · ${i.subject}', style: Txt.small.copyWith(fontWeight: FontWeight.w700)),
          Text('${i.teacherName} t’invite dans la classe ${i.className}', style: Txt.body),
          if (i.replaces != null) Text('Tu quitteras la classe ${i.replaces}.', style: Txt.small),
          NeoButton(label: 'Accepter', onPressed: busy ? null : () => _accept(context)),
          LinkButton('Refuser', onPressed: busy ? null : onDecline),
        ],
      ),
    );
  }
}
