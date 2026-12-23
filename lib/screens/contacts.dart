import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';
import 'groupes.dart' show couleurDe;

/// E-mails groupés et numéros des parents (responsables).
class EcranContacts extends StatefulWidget {
  final Donnees donnees;
  const EcranContacts({super.key, required this.donnees});
  @override
  State<EcranContacts> createState() => _EcranContactsState();
}

class _EcranContactsState extends State<EcranContacts> {
  Donnees get d => widget.donnees;
  String _cible = 'session'; // session | impayes | g:<id> | a:<id>
  String _modele = 'info';
  final _objet = TextEditingController();
  final _message = TextEditingController();
  String? _sessionVue;

  // ---------------------------------------------------------------- Destinataires
  List<Inscription> get _enfants {
    final base = d.inscriptionsSession.where((i) => i.statut != 'refuse');
    if (_cible == 'impayes') return base.where((i) => d.reste(i) > 0).toList();
    if (_cible.startsWith('g:')) return base.where((i) => d.affectations[i.id] == _cible.substring(2)).toList();
    if (_cible.startsWith('a:')) {
      final a = _activite;
      if (a == null) return [];
      return base.where((i) => a.groupes.isEmpty || a.groupes.contains(d.affectations[i.id])).toList();
    }
    return base.toList();
  }

  Activite? get _activite {
    if (!_cible.startsWith('a:')) return null;
    for (final a in d.activites) {
      if (a.id == _cible.substring(2)) return a;
    }
    return null;
  }

  List<String> get _emails {
    final s = <String>{};
    for (final i in _enfants) {
      final e = i.email.trim().toLowerCase();
      if (e.contains('@')) s.add(e);
    }
    return s.toList()..sort();
  }

  List<String> get _numeros {
    final s = <String>{};
    for (final i in _enfants) {
      for (final k in ['mere_tel', 'pere_tel']) {
        final t = texte(i.data[k]).replaceAll(RegExp(r'[^0-9+]'), '');
        if (t.length >= 10) s.add(t);
      }
    }
    return s.toList();
  }

  // ---------------------------------------------------------------- Modèles de message
  void _appliquerModele() {
    final org = d.organisme.nom.isEmpty ? 'L\'équipe du centre de loisirs' : 'L\'équipe de ${d.organisme.nom}';
    final tel = d.organisme.telephone.isEmpty ? '' : '\nPour toute question : ${d.organisme.telephone}';
    final session = d.sessionChoisie ?? '';
    switch (_modele) {
      case 'sortie':
        final a = _activite;
        if (a == null) {
          _objet.text = 'Rappel : sortie';
          _message.text = 'Bonjour,\n\nPetit rappel concernant la sortie prévue.\n\n$org$tel';
        } else {
          final lieu = a.lieu.isEmpty ? '' : ' (${a.lieu})';
          final horaires = a.horaires.isEmpty ? '' : ', ${a.horaires}';
          final materiel = a.materiel.isEmpty ? '' : '\n\nMerci de prévoir : ${a.materiel}.';
          _objet.text = 'Rappel : ${a.titre} – ${jourLong(a.jour)}';
          _message.text = 'Bonjour,\n\nPetit rappel : ${a.titre}$lieu le ${jourLong(a.jour)}$horaires.$materiel\n\nMerci et à bientôt,\n$org$tel';
        }
      case 'paiement':
        _objet.text = 'Centre de loisirs $session : paiement en attente';
        _message.text = 'Bonjour,\n\nSauf erreur de notre part, le paiement de l\'inscription de votre enfant au centre de loisirs ($session) n\'a pas encore été reçu en totalité. '
            'Merci de régulariser dès que possible.\n\nSi vous avez déjà effectué le paiement, merci de ne pas tenir compte de ce message.\n\n$org$tel';
      default:
        _objet.text = 'Centre de loisirs $session';
        _message.text = 'Bonjour,\n\n\n\n$org$tel';
    }
  }

  // ---------------------------------------------------------------- Envoi
  Future<void> _ouvrirMessagerie({bool gmail = false}) async {
    final emails = _emails;
    if (emails.isEmpty) return afficherMessage(context, 'Aucune adresse e-mail pour cette sélection.', erreur: true);
    final enc = Uri.encodeComponent;
    final url = gmail
        ? 'https://mail.google.com/mail/?view=cm&fs=1&bcc=${enc(emails.join(','))}&su=${enc(_objet.text)}&body=${enc(_message.text)}'
        : 'mailto:?bcc=${emails.join(',')}&subject=${enc(_objet.text)}&body=${enc(_message.text)}';
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) afficherMessage(context, 'Impossible d\'ouvrir la messagerie. Utilise « Copier les e-mails ».', erreur: true);
  }

  Future<void> _copier(List<String> l, String quoi) async {
    if (l.isEmpty) return afficherMessage(context, 'Rien à copier pour cette sélection.', erreur: true);
    await Clipboard.setData(ClipboardData(text: l.join(quoi == 'e-mails' ? ', ' : '\n')));
    if (mounted) afficherMessage(context, '${l.length} $quoi copiés.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          if (_sessionVue != d.sessionChoisie) {
            _sessionVue = d.sessionChoisie;
            _cible = 'session';
            _appliquerModele();
          }
          final sorties = d.activites.where((a) => a.session == d.sessionChoisie && a.sortie).toList()..sort((a, b) => a.jour.compareTo(b.jour));
          final cibles = <String, String>{
            'session': d.sessionChoisie == null ? 'Toutes les familles' : 'Toute la session',
            'impayes': 'Paiement en attente',
            for (final g in d.groupesSession) 'g:${g.id}': 'Groupe ${g.nom}',
            for (final a in sorties) 'a:${a.id}': '🚌 ${a.titre} (${jourCourt(a.jour)})',
          };
          if (!cibles.containsKey(_cible)) _cible = 'session';
          final emails = _emails, numeros = _numeros, enfants = _enfants;

          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const Text('Contacter les parents', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              const Text('Les e-mails partent depuis ta messagerie, avec les parents en copie cachée : ils ne voient pas les adresses des autres.',
                  style: TextStyle(color: Couleurs.gris, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              const Text('À qui ?', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final e in cibles.entries)
                  ChoiceChip(
                    avatar: e.key.startsWith('g:')
                        ? CircleAvatar(backgroundColor: couleurDe(d.groupes.firstWhere((g) => g.id == e.key.substring(2)).couleur), radius: 6)
                        : null,
                    label: Text(e.value),
                    selected: _cible == e.key,
                    onSelected: (_) => setState(() {
                      _cible = e.key;
                      _modele = e.key.startsWith('a:') ? 'sortie' : e.key == 'impayes' ? 'paiement' : _modele == 'sortie' || _modele == 'paiement' ? 'info' : _modele;
                      _appliquerModele();
                    }),
                  ),
              ]),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const Icon(Icons.family_restroom, color: Couleurs.encre),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${enfants.length} enfant(s) · ${emails.length} adresse(s) e-mail · ${numeros.length} numéro(s)',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                const Text('Modèle :', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _modele,
                    isDense: true,
                    decoration: const InputDecoration(isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'info', child: Text('Information générale')),
                      DropdownMenuItem(value: 'sortie', child: Text('Rappel de sortie')),
                      DropdownMenuItem(value: 'paiement', child: Text('Rappel de paiement')),
                    ],
                    onChanged: (v) => setState(() {
                      _modele = v ?? 'info';
                      _appliquerModele();
                    }),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              TextField(controller: _objet, decoration: const InputDecoration(labelText: 'Objet')),
              const SizedBox(height: 10),
              TextField(controller: _message, minLines: 6, maxLines: 14, decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true)),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => _ouvrirMessagerie(), icon: const Icon(Icons.send_outlined), label: const Text('Ouvrir ma messagerie')),
                OutlinedButton.icon(onPressed: () => _ouvrirMessagerie(gmail: true), icon: const Icon(Icons.mail_outline), label: const Text('Ouvrir dans Gmail')),
                OutlinedButton.icon(onPressed: () => _copier(emails, 'e-mails'), icon: const Icon(Icons.copy), label: const Text('Copier les e-mails')),
                OutlinedButton.icon(onPressed: () => _copier(numeros, 'numéros'), icon: const Icon(Icons.sms_outlined), label: const Text('Copier les numéros (SMS)')),
              ]),
              const SizedBox(height: 8),
              const Text('Astuce SMS : colle les numéros dans un nouveau message groupé sur ton téléphone.', style: TextStyle(color: Couleurs.gris, fontSize: 12)),
            ],
          );
        },
      );
}
