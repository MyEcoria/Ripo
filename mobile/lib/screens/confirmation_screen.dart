import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../app_scope.dart';
import '../theme.dart';
import '../widgets/feedback.dart';
import '../widgets/neo_button.dart';
import '../widgets/ripo.dart';

/// Ouverture du lien de confirmation reçu par email (`ripo://app/confirmer?token=…`).
class ConfirmationScreen extends StatefulWidget {
  /// Crée l'écran ; le jeton du lien est envoyé au serveur dès l'ouverture.
  const ConfirmationScreen({super.key, required this.token});

  final String token;

  @override
  State<ConfirmationScreen> createState() => _ConfirmationScreenState();
}

class _ConfirmationScreenState extends State<ConfirmationScreen> {
  bool _loading = true;
  String? _role;
  String _email = '';
  String _error = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _confirm();
  }

  bool _started = false;

  Future<void> _confirm() async {
    final session = SessionScope.of(context);
    try {
      final res = await session.confirmEmail(widget.token);
      if (mounted) {
        setState(() {
          _role = res.role;
          _email = res.email;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ok = _error.isEmpty;
    return Scaffold(
      body: SafeArea(
        child: _loading
            ? const LoadingView(text: 'Confirmation…')
            : Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        Center(child: Ripo(size: 140, mood: ok ? Mood.win : Mood.oops)),
                        Text(
                          ok ? 'Adresse vérifiée !' : 'Lien impossible à utiliser',
                          style: Txt.title,
                          textAlign: TextAlign.center,
                        ),
                        Text(_message(), style: Txt.body, textAlign: TextAlign.center),
                        if (!ok || _role != 'teacher')
                          NeoButton.primary(
                            label: ok ? 'Me connecter' : 'Retour à la connexion',
                            onPressed: _goToLogin,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  /// Garde le lien vérifié en mémoire (après déconnexion éventuelle), puis revient à la connexion.
  Future<void> _goToLogin() async {
    final session = SessionScope.of(context);
    final nav = Navigator.of(context);
    if (_error.isEmpty) {
      if (session.user != null) await session.logout();
      session.setPendingConfirmation(_email, widget.token);
    }
    nav.popUntil((r) => r.isFirst);
  }

  String _message() {
    if (_error.isNotEmpty) return _error;
    if (_role == 'teacher') {
      return 'Ton adresse est vérifiée. Les professeurs utilisent le site web.';
    }
    return 'Dernière étape : connecte-toi pour activer ton compte.';
  }
}
