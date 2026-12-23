import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';

/// Comptes de l'équipe (réservé à l'admin).
class EcranEquipe extends StatefulWidget {
  final Donnees donnees;
  const EcranEquipe({super.key, required this.donnees});
  @override
  State<EcranEquipe> createState() => _EcranEquipeState();
}

class _EcranEquipeState extends State<EcranEquipe> {
  late Future<List<Membre>> _membres = Api.membres();

  void _recharger() => setState(() => _membres = Api.membres());

  Future<void> _ajouter() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _DialogueMembre());
    if (ok == true) _recharger();
  }

  Future<void> _modifier(Membre m) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogueMembre(membre: m));
    if (ok == true) _recharger();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Membre>>(
        future: _membres,
        builder: (context, snap) {
          if (snap.hasError) {
            return MessageCentre(icone: Icons.cloud_off, texte: messageErreur(snap.error!),
                action: FilledButton(onPressed: _recharger, child: const Text('Réessayer')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final membres = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Row(children: [
                const Expanded(child: Text('Équipe du centre', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
                FilledButton.icon(onPressed: _ajouter, icon: const Icon(Icons.person_add_alt), label: const Text('Ajouter')),
              ]),
              const SizedBox(height: 6),
              const Text(
                'Responsable : accès à tout. Animateur : appel, groupes et planning, avec les infos utiles des enfants (santé, contacts d\'urgence, personnes autorisées) — sans inscriptions complètes, documents ni paiements.',
                style: TextStyle(color: Couleurs.gris, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final m in membres)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: m.role == 'admin' ? const Color(0xFFFFF1D6) : const Color(0xFFE2F4EF),
                        child: Icon(m.role == 'admin' ? Icons.star : Icons.person, color: Couleurs.encre),
                      ),
                      title: Text(m.nom.isEmpty ? m.email : m.nom,
                          style: TextStyle(fontWeight: FontWeight.w800, decoration: m.actif ? null : TextDecoration.lineThrough)),
                      subtitle: Text(m.email),
                      trailing: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Pastille(rolesLibelles[m.role] ?? m.role),
                        if (!m.actif) const Pastille('Désactivé', fond: Color(0xFFEEEEEE), couleur: Color(0xFF666666)),
                        const Icon(Icons.chevron_right),
                      ]),
                      onTap: () => _modifier(m),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class _DialogueMembre extends StatefulWidget {
  final Membre? membre;
  const _DialogueMembre({this.membre});
  @override
  State<_DialogueMembre> createState() => _DialogueMembreState();
}

class _DialogueMembreState extends State<_DialogueMembre> {
  late final _nom = TextEditingController(text: widget.membre?.nom ?? '');
  late final _email = TextEditingController(text: widget.membre?.email ?? '');
  final _mdp = TextEditingController();
  late String _role = widget.membre?.role ?? 'animateur';
  late bool _actif = widget.membre?.actif ?? true;
  bool _envoi = false;
  String? _erreur;

  bool get _nouveau => widget.membre == null;

  Future<void> _valider() async {
    setState(() { _envoi = true; _erreur = null; });
    try {
      if (_nouveau) {
        final cree = await Api.ajouterMembre(email: _email.text, nom: _nom.text.trim(), role: _role, motDePasse: _mdp.text);
        if (!mounted) return;
        Navigator.pop(context, true);
        afficherMessage(context, cree
            ? 'Compte créé. Transmets l\'e-mail et le mot de passe à ${_nom.text.trim()}.'
            : 'Ce compte existait déjà : il a été ajouté à l\'équipe avec son mot de passe habituel.');
      } else {
        final m = widget.membre!
          ..nom = _nom.text.trim()
          ..role = _role
          ..actif = _actif;
        await Api.modifierMembre(m);
        if (_mdp.text.isNotEmpty) await Api.changerMotDePasse(m.userId, _mdp.text);
        if (!mounted) return;
        Navigator.pop(context, true);
        afficherMessage(context, 'Modifications enregistrées.');
      }
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(_nouveau ? 'Ajouter un membre' : 'Modifier le membre'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: _nom, decoration: const InputDecoration(labelText: 'Nom et prénom')),
              const SizedBox(height: 10),
              TextField(
                controller: _email,
                enabled: _nouveau,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail (identifiant de connexion)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Rôle'),
                items: rolesLibelles.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setState(() => _role = v ?? _role),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _mdp,
                decoration: InputDecoration(
                  labelText: _nouveau ? 'Mot de passe (8 caractères min.)' : 'Nouveau mot de passe (facultatif)',
                  helperText: _nouveau ? 'Inutile si la personne a déjà un compte (appli gdc).' : null,
                ),
              ),
              if (!_nouveau)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Compte actif', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Désactivé = ne peut plus se connecter au logiciel'),
                  value: _actif,
                  onChanged: (v) => setState(() => _actif = v),
                ),
              if (_erreur != null) ...[
                const SizedBox(height: 10),
                Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: _envoi ? null : _valider, child: Text(_nouveau ? 'Ajouter' : 'Enregistrer')),
        ],
      );
}
