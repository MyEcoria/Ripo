import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/server_address.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/neo_button.dart';
import 'auth_frame.dart';
import 'inscription_screen.dart';
import 'server_dialog.dart';

/// Connexion de l'élève (les professeurs sont refusés).
class ConnexionScreen extends StatefulWidget {
  /// Crée l'écran de connexion.
  const ConnexionScreen({super.key});

  @override
  State<ConnexionScreen> createState() => _ConnexionScreenState();
}

class _ConnexionScreenState extends State<ConnexionScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!isEmail(_email.text)) return setState(() => _error = 'Écris une adresse email valide.');
    if (_password.text.isEmpty) return setState(() => _error = 'Écris ton mot de passe.');
    final session = SessionScope.of(context);
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await session.login(_email.text.trim(), _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
    title: 'Me connecter',
    form: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        LabeledField(
          label: 'Adresse email',
          controller: _email,
          keyboard: TextInputType.emailAddress,
          hint: 'prenom.nom@exemple.fr',
          autofill: const [AutofillHints.email],
          onChanged: () => setState(() => _error = ''),
        ),
        LabeledField(
          label: 'Mot de passe',
          controller: _password,
          obscure: true,
          autofill: const [AutofillHints.password],
          onChanged: () => setState(() => _error = ''),
        ),
        ErrorText(_error),
        NeoButton.primary(label: 'Me connecter', onPressed: _busy ? null : _submit),
      ],
    ),
    footer: Column(
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Pas encore de compte ? '),
            LinkButton(
              'Créer un compte',
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const InscriptionScreen())),
            ),
          ],
        ),
        LinkButton(
          'Serveur',
          onPressed: () async {
            await showServerDialog(context);
            if (mounted) setState(() {});
          },
        ),
        Text('Serveur : ${serverLabel(SessionScope.of(context).api.baseUrl)}', style: Txt.small),
      ],
    ),
  );
}
