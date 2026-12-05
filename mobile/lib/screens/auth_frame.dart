import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/neo_card.dart';
import '../widgets/ripo.dart';

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

/// Vrai si l'adresse a une forme valide (même règle que le site).
bool isEmail(String v) => _email.hasMatch(v.trim());

/// Page commune à Connexion et Inscription : logo, titre + Ripo, carte, pied de page.
class AuthFrame extends StatelessWidget {
  /// Crée la page d'authentification.
  const AuthFrame({super.key, required this.title, required this.form, required this.footer});

  final String title;
  final Widget form;
  final Widget footer;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Text('Défi puis réplique', style: Txt.heading),
                Row(
                  children: [
                    Expanded(child: Text(title, style: Txt.title)),
                    const Ripo(size: 96),
                  ],
                ),
                NeoCard(radius: 22, padding: const EdgeInsets.all(20), child: form),
                Center(child: footer),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Champ de formulaire avec son libellé en gras au-dessus.
class LabeledField extends StatelessWidget {
  /// Crée un champ.
  const LabeledField({
    super.key,
    required this.label,
    required this.controller,
    this.keyboard,
    this.obscure = false,
    this.hint,
    this.help,
    this.maxLength,
    this.autofill,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType? keyboard;
  final bool obscure;
  final String? hint;
  final String? help;
  final int? maxLength;
  final Iterable<String>? autofill;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      Text(label, style: Txt.body),
      TextField(
        controller: controller,
        keyboardType: keyboard,
        obscureText: obscure,
        maxLength: maxLength,
        autofillHints: autofill,
        onChanged: (_) => onChanged?.call(),
        decoration: InputDecoration(hintText: hint, counterText: ''),
      ),
      if (help != null) Text(help!, style: Txt.small),
    ],
  );
}
