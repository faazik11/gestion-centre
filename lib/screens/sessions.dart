import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';

/// Périodes d'accueil (dates, tarif). Réservé à l'admin.
class EcranSessions extends StatelessWidget {
  final Donnees donnees;
  const EcranSessions({super.key, required this.donnees});

  Future<void> _editer(BuildContext context, SessionCentre? s, {String? nomPropose}) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogueSession(session: s, nomPropose: nomPropose));
    if (ok == true) donnees.charger();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: donnees,
        builder: (context, _) {
          final sansDates = donnees.nomsSessions.where((n) => !donnees.sessions.any((s) => s.nom == n)).toList();
          final f = DateFormat('d MMM yyyy', 'fr_FR');
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              _CarteOrganisme(donnees: donnees),
              const SizedBox(height: 22),
              Row(children: [
                const Expanded(child: Text('Sessions', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
                FilledButton.icon(onPressed: () => _editer(context, null), icon: const Icon(Icons.add), label: const Text('Nouvelle')),
              ]),
              const SizedBox(height: 6),
              const Text(
                'Le nom doit être le même que celui du formulaire des parents (onglet « Modifier le formulaire » de l\'admin web) pour que les inscriptions y soient rattachées.',
                style: TextStyle(color: Couleurs.gris, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              for (final s in donnees.sessions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: const CircleAvatar(backgroundColor: Color(0xFFFFF1D6), child: Icon(Icons.event, color: Couleurs.encre)),
                      title: Text(s.nom, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('Du ${f.format(s.debut)} au ${f.format(s.fin)} · ${s.tarif.toStringAsFixed(s.tarif % 1 == 0 ? 0 : 2)} € · '
                          '${donnees.inscriptions.where((i) => i.session == s.nom).length} inscrit(s)'),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _editer(context, s),
                    ),
                  ),
                ),
              for (final n in sansDates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    color: const Color(0xFFFFFBF3),
                    child: ListTile(
                      leading: const Icon(Icons.warning_amber, color: Couleurs.soleil),
                      title: Text(n, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: const Text('Des inscriptions existent mais la session n\'a pas de dates : ajoute-les pour faire l\'appel.'),
                      trailing: FilledButton(onPressed: () => _editer(context, null, nomPropose: n), child: const Text('Ajouter')),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class _DialogueSession extends StatefulWidget {
  final SessionCentre? session;
  final String? nomPropose;
  const _DialogueSession({this.session, this.nomPropose});
  @override
  State<_DialogueSession> createState() => _DialogueSessionState();
}

class _DialogueSessionState extends State<_DialogueSession> {
  late final _nom = TextEditingController(text: widget.session?.nom ?? widget.nomPropose ?? '');
  late final _tarif = TextEditingController(text: widget.session == null ? '' : widget.session!.tarif.toString());
  late DateTimeRange? _dates = widget.session == null ? null : DateTimeRange(start: widget.session!.debut, end: widget.session!.fin);
  String? _erreur;
  bool _envoi = false;

  Future<void> _choisirDates() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
      initialDateRange: _dates,
      locale: const Locale('fr', 'FR'),
    );
    if (r != null) setState(() => _dates = r);
  }

  Future<void> _valider() async {
    final nom = _nom.text.trim();
    final tarif = double.tryParse(_tarif.text.replaceAll(',', '.').trim()) ?? 0;
    if (nom.isEmpty || _dates == null) {
      setState(() => _erreur = 'Indique un nom et des dates.');
      return;
    }
    setState(() { _envoi = true; _erreur = null; });
    try {
      await Api.enregistrerSession(SessionCentre(nom: nom, debut: _dates!.start, fin: _dates!.end, tarif: tarif), ancienNom: widget.session?.nom);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('EEE d MMM yyyy', 'fr_FR');
    return AlertDialog(
      title: Text(widget.session == null ? 'Nouvelle session' : 'Modifier la session'),
      content: SizedBox(
        width: 400,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: _nom, decoration: const InputDecoration(labelText: 'Nom (ex. Février 2027)')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _choisirDates,
            icon: const Icon(Icons.date_range),
            label: Text(_dates == null ? 'Choisir les dates' : 'Du ${f.format(_dates!.start)}\nau ${f.format(_dates!.end)}'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _tarif,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Tarif par enfant (€)'),
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 10),
            Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _valider, child: const Text('Enregistrer')),
      ],
    );
  }
}

/// Coordonnées de l'organisme, reprises sur les reçus et attestations.
class _CarteOrganisme extends StatefulWidget {
  final Donnees donnees;
  const _CarteOrganisme({required this.donnees});
  @override
  State<_CarteOrganisme> createState() => _CarteOrganismeState();
}

class _CarteOrganismeState extends State<_CarteOrganisme> {
  late final Organisme o = widget.donnees.organisme;
  late final _champs = <String, TextEditingController>{
    'nom': TextEditingController(text: o.nom),
    'responsable': TextEditingController(text: o.responsable),
    'adresse': TextEditingController(text: o.adresse),
    'ville': TextEditingController(text: o.ville),
    'telephone': TextEditingController(text: o.telephone),
    'email': TextEditingController(text: o.email),
    'siret': TextEditingController(text: o.siret),
  };
  bool _envoi = false;

  Future<void> _enregistrer() async {
    o
      ..nom = _champs['nom']!.text.trim()
      ..responsable = _champs['responsable']!.text.trim()
      ..adresse = _champs['adresse']!.text.trim()
      ..ville = _champs['ville']!.text.trim()
      ..telephone = _champs['telephone']!.text.trim()
      ..email = _champs['email']!.text.trim()
      ..siret = _champs['siret']!.text.trim();
    setState(() => _envoi = true);
    try {
      await Api.enregistrerOrganisme(o);
      if (mounted) afficherMessage(context, 'Coordonnées enregistrées.');
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Widget _champ(String cle, String libelle, {double largeur = 300}) => SizedBox(
        width: largeur,
        child: TextField(controller: _champs[cle], decoration: InputDecoration(labelText: libelle, isDense: true)),
      );

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Organisme', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const Text('Ces informations apparaissent en en-tête des reçus et attestations.',
                style: TextStyle(color: Couleurs.gris, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _champ('nom', 'Nom de l\'association / du centre'),
              _champ('responsable', 'Responsable (signataire)'),
              _champ('adresse', 'Adresse', largeur: 610),
              _champ('ville', 'Ville (« Fait à… »)'),
              _champ('telephone', 'Téléphone'),
              _champ('email', 'E-mail'),
              _champ('siret', 'SIRET (facultatif)'),
            ]),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _envoi ? null : _enregistrer, icon: const Icon(Icons.save_outlined), label: const Text('Enregistrer')),
          ]),
        ),
      );
}
