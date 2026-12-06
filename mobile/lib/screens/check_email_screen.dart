import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/neo_button.dart';
import 'auth_frame.dart';

/// « Vérifie tes emails » : le compte est créé mais pas encore confirmé.
class CheckEmailScreen extends StatefulWidget {
  /// Crée l'écran pour l'adresse à qui l'email a été envoyé.
  const CheckEmailScreen({super.key, required this.email});

  final String email;

  @override
  State<CheckEmailScreen> createState() => _CheckEmailScreenState();
}

class _CheckEmailScreenState extends State<CheckEmailScreen> {
  String _info = '';
  bool _failed = false;

  Future<void> _resend() async {
    final session = SessionScope.of(context);
    try {
      await session.resendConfirmation(widget.email);
      if (mounted) {
        setState(() {
          _info = 'Email renvoyé.';
          _failed = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _info = e.message;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
    title: 'Vérifie tes emails',
    form: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(
          'Nous avons envoyé un email à ${widget.email}. Ouvre le lien qu’il contient sur ce téléphone '
          'pour confirmer ton adresse : l’app s’ouvrira.',
          style: Txt.body,
        ),
        if (_info.isNotEmpty) Text(_info, style: _failed ? Txt.error : Txt.body),
        NeoButton.primary(
          label: "J'ai confirmé, me connecter",
          onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
        ),
      ],
    ),
    footer: LinkButton("Renvoyer l'email", onPressed: _resend),
  );
}
