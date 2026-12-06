import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/neo_button.dart';
import 'auth_frame.dart';
import 'check_email_screen.dart';

/// Premier message d'erreur de saisie, ou '' si tout est valide.
String checkSignup({
  required String first,
  required String last,
  required String email,
  required String password,
}) {
  if (first.trim().isEmpty) return 'Écris ton prénom.';
  if (last.trim().isEmpty) return 'Écris ton nom.';
  if (!isEmail(email)) return 'Écris une adresse email valide.';
  if (password.length < 8) return 'Le mot de passe doit avoir au moins 8 caractères.';
  return '';
}

/// Inscription d'un élève.
class InscriptionScreen extends StatefulWidget {
  /// Crée l'écran d'inscription.
  const InscriptionScreen({super.key});

  @override
  State<InscriptionScreen> createState() => _InscriptionScreenState();
}

class _InscriptionScreenState extends State<InscriptionScreen> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_first, _last, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _clear() => setState(() => _error = '');

  Future<void> _submit() async {
    final problem = checkSignup(
      first: _first.text,
      last: _last.text,
      email: _email.text,
      password: _password.text,
    );
    if (problem.isNotEmpty) return setState(() => _error = problem);
    final session = SessionScope.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final pending = await session.register(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (pending == null) return nav.popUntil((r) => r.isFirst);
      await nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => CheckEmailScreen(email: pending)));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
    title: 'Créer mon compte',
    form: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        LabeledField(
          label: 'Prénom',
          controller: _first,
          maxLength: 60,
          autofill: const [AutofillHints.givenName],
          onChanged: _clear,
        ),
        LabeledField(
          label: 'Nom',
          controller: _last,
          maxLength: 60,
          autofill: const [AutofillHints.familyName],
          onChanged: _clear,
        ),
        LabeledField(
          label: 'Adresse email',
          controller: _email,
          keyboard: TextInputType.emailAddress,
          hint: 'prenom.nom@exemple.fr',
          maxLength: 254,
          autofill: const [AutofillHints.email],
          onChanged: _clear,
        ),
        LabeledField(
          label: 'Mot de passe',
          controller: _password,
          obscure: true,
          maxLength: 128,
          help: '8 caractères minimum.',
          autofill: const [AutofillHints.newPassword],
          onChanged: _clear,
        ),
        const Text(
          'Ton professeur t’a invité avec cette adresse email ? Tu rejoindras sa classe dès l’inscription terminée.',
          style: Txt.small,
        ),
        ErrorText(_error),
        NeoButton.primary(label: 'Créer mon compte élève', onPressed: _busy ? null : _submit),
      ],
    ),
    footer: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Déjà un compte ? '),
        LinkButton('Me connecter', onPressed: () => Navigator.pop(context)),
      ],
    ),
  );
}
