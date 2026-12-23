import 'package:flutter/material.dart';

import '../services/api.dart';
import '../widgets/commun.dart';

class EcranConnexion extends StatefulWidget {
  final String? message;
  const EcranConnexion({super.key, this.message});
  @override
  State<EcranConnexion> createState() => _EcranConnexionState();
}

class _EcranConnexionState extends State<EcranConnexion> {
  final _email = TextEditingController();
  final _mdp = TextEditingController();
  bool _envoi = false;
  bool _voir = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _erreur = widget.message;
  }

  Future<void> _connexion() async {
    if (_email.text.trim().isEmpty || _mdp.text.isEmpty) {
      setState(() => _erreur = 'Renseigne ton e-mail et ton mot de passe.');
      return;
    }
    setState(() { _envoi = true; _erreur = null; });
    try {
      await Api.connexion(_email.text, _mdp.text);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Couleurs.encre,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text('🎒', style: TextStyle(fontSize: 44), textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      const Text('Centre de Loisirs',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Couleurs.encre)),
                      const Text('Espace équipe', textAlign: TextAlign.center, style: TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email, AutofillHints.username],
                        decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.mail_outline)),
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _mdp,
                        obscureText: !_voir,
                        autofillHints: const [AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: 'Mot de passe',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_voir ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _voir = !_voir),
                          ),
                        ),
                        onSubmitted: (_) => _connexion(),
                      ),
                      if (_erreur != null) ...[
                        const SizedBox(height: 12),
                        Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _envoi ? null : _connexion,
                        child: _envoi
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Se connecter'),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
