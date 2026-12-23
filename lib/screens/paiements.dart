import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/documents_pdf.dart';
import '../services/donnees.dart';
import '../services/exports.dart';
import '../widgets/commun.dart';

/// Suivi des paiements de la session (responsables).
class EcranPaiements extends StatefulWidget {
  final Donnees donnees;
  const EcranPaiements({super.key, required this.donnees});
  @override
  State<EcranPaiements> createState() => _EcranPaiementsState();
}

class _EcranPaiementsState extends State<EcranPaiements> {
  Donnees get d => widget.donnees;
  String _filtre = 'impayes';
  String _recherche = '';

  void _ouvrir(Inscription i) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text('Paiements · ${i.enfantNom}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [PanneauPaiements(inscription: i, donnees: d)]),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final tous = d.inscriptionsSession.where((i) => i.statut != 'refuse').toList();
          final attendu = tous.fold(0.0, (t, i) => t + d.du(i));
          final encaisse = tous.fold(0.0, (t, i) => t + d.recu(i));
          final reste = tous.fold(0.0, (t, i) => t + d.reste(i));
          final q = _recherche.toLowerCase().trim();
          final liste = tous.where((i) {
            if (_filtre == 'impayes' && d.reste(i) <= 0) return false;
            if (_filtre == 'soldes' && d.reste(i) > 0) return false;
            return q.isEmpty || i.enfantNom.toLowerCase().contains(q);
          }).toList();

          Widget stat(String v, String t, Color c) => Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(child: Text(v, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: c))),
                      Text(t, style: const TextStyle(fontSize: 12, color: Couleurs.gris, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              );

          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              if (d.sessionChoisie == null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('Astuce : choisis une session en haut pour voir ses paiements.', style: TextStyle(color: Couleurs.gris)),
                ),
              Row(children: [
                stat(euros(encaisse), 'Encaissé', Couleurs.menthe),
                const SizedBox(width: 8),
                stat(euros(reste), 'Reste à encaisser', Couleurs.corail),
                const SizedBox(width: 8),
                stat(euros(attendu), 'Total attendu', Couleurs.encre),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(hintText: 'Rechercher un enfant', prefixIcon: Icon(Icons.search), isDense: true),
                    onChanged: (v) => setState(() => _recherche = v),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.outlined(
                  tooltip: 'Copier le tableau (pour Excel / Google Sheets)',
                  icon: const Icon(Icons.table_view),
                  onPressed: () => copierTableau(
                    context,
                    ['Enfant', 'Session', 'Montant dû', 'Reçu', 'Reste', 'Détail des paiements'],
                    [
                      for (final i in liste)
                        [
                          i.enfantNom, i.session, euros(d.du(i)), euros(d.recu(i)), euros(d.reste(i)),
                          d.paiementsDe(i).map((p) => '${DateFormat('dd/MM/yyyy').format(p.date)} ${moyensPaiement[p.moyen]} ${euros(p.montant)}').join(' ; '),
                        ],
                    ],
                    quoi: 'Tableau des paiements',
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, children: [
                for (final e in {'impayes': 'Reste à payer', 'soldes': 'Soldés', 'tous': 'Tous'}.entries)
                  ChoiceChip(label: Text(e.value), selected: _filtre == e.key, onSelected: (_) => setState(() => _filtre = e.key)),
              ]),
              const SizedBox(height: 10),
              if (liste.isEmpty)
                MessageCentre(icone: Icons.check_circle_outline, texte: _filtre == 'impayes' ? 'Tout est réglé 👍' : 'Aucun enfant.')
              else
                for (final i in liste)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('Dû ${euros(d.du(i))}${i.tarifSpecial != null ? ' (tarif spécial)' : ''} · Reçu ${euros(d.recu(i))}'
                            '${d.paiementsDe(i).isEmpty && i.paye ? ' · marqué payé' : ''}'),
                        trailing: d.reste(i) <= 0
                            ? const Pastille('Soldé', fond: Color(0xFFE2F4EF), couleur: Color(0xFF18715F))
                            : Pastille('Reste ${euros(d.reste(i))}', fond: const Color(0xFFFDE8E1), couleur: const Color(0xFFB5462C)),
                        onTap: () => _ouvrir(i),
                      ),
                    ),
                  ),
            ],
          );
        },
      );
}

/// Bloc « Paiements » d'un enfant : montant dû, paiements reçus, reçus et attestation PDF.
class PanneauPaiements extends StatelessWidget {
  final Inscription inscription;
  final Donnees donnees;
  const PanneauPaiements({super.key, required this.inscription, required this.donnees});

  Inscription get i => inscription;
  Donnees get d => donnees;

  Future<void> _ajouter(BuildContext context) async {
    final p = await showDialog<Paiement>(context: context, builder: (_) => _DialoguePaiement(inscription: i, reste: d.reste(i)));
    if (p == null) return;
    d.paiements.add(p);
    try {
      i.paye = await Api.estPaye(i.id);
    } catch (_) {}
    d.paiementsModifies();
    if (context.mounted) afficherMessage(context, 'Paiement de ${euros(p.montant)} enregistré.');
  }

  Future<void> _supprimer(BuildContext context, Paiement p) async {
    final ok = await confirmer(context, 'Supprimer le paiement', 'Supprimer le paiement de ${euros(p.montant)} du ${DateFormat('dd/MM/yyyy').format(p.date)} ?',
        bouton: 'Supprimer', danger: true);
    if (!ok) return;
    try {
      await Api.supprimerPaiement(p.id);
      d.paiements.removeWhere((x) => x.id == p.id);
      i.paye = await Api.estPaye(i.id);
      d.paiementsModifies();
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  Future<void> _tarif(BuildContext context) async {
    final ctrl = TextEditingController(text: i.tarifSpecial?.toString() ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tarif spécial'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tarif normal de la session : ${euros(d.session?.tarif ?? d.du(i))}'),
          const SizedBox(height: 10),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Tarif pour cet enfant (€)', helperText: 'Laisse vide pour revenir au tarif normal'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (r == null) return;
    final v = r.trim().isEmpty ? null : double.tryParse(r.replaceAll(',', '.').trim());
    if (r.trim().isNotEmpty && v == null) {
      if (context.mounted) afficherMessage(context, 'Montant invalide.', erreur: true);
      return;
    }
    try {
      await Api.changerTarifSpecial(i.id, v);
      i.tarifSpecial = v;
      i.paye = await Api.estPaye(i.id);
      d.paiementsModifies();
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  void _recu(BuildContext context, Paiement p) => DocumentsPdf.apercu(
        context,
        'Reçu ${p.numeroRecu}',
        'Recu-${p.numeroRecu}-${i.enfantNom.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.pdf',
        () => DocumentsPdf.recu(organisme: d.organisme, inscription: i, paiement: p, session: _session(), du: d.du(i), totalRecu: d.recu(i)),
      );

  SessionCentre? _session() {
    for (final s in d.sessions) {
      if (s.nom == i.session) return s;
    }
    return null;
  }

  void _attestation(BuildContext context) => DocumentsPdf.apercu(
        context,
        'Attestation · ${i.enfantNom}',
        'Attestation-${i.enfantNom.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.pdf',
        () async {
          final s = _session();
          var jours = <DateTime>[];
          if (s != null) {
            final pres = await Api.presencesEntre(s.debut, s.fin);
            jours = pres.where((p) => p.inscriptionId == i.id && p.statut == 'present').map((p) => p.jour).toList();
          }
          return DocumentsPdf.attestation(organisme: d.organisme, inscription: i, session: s, joursPresents: jours, paiements: d.paiementsDe(i), du: d.du(i));
        },
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final ps = d.paiementsDe(i);
          final reste = d.reste(i);
          return Card(
            color: const Color(0xFFFFFBF3),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('💳 Paiements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                  reste <= 0
                      ? const Pastille('Soldé', fond: Color(0xFFE2F4EF), couleur: Color(0xFF18715F))
                      : Pastille('Reste ${euros(reste)}', fond: const Color(0xFFFDE8E1), couleur: const Color(0xFFB5462C)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('Montant dû : ${euros(d.du(i))}${i.tarifSpecial != null ? ' (tarif spécial)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('Reçu : ${euros(d.recu(i))}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextButton(onPressed: () => _tarif(context), child: const Text('Modifier le tarif')),
                ]),
                if (ps.isEmpty && i.paye)
                  const Text('Marqué « payé » sans détail du paiement.', style: TextStyle(color: Couleurs.gris, fontSize: 13)),
                if (ps.isNotEmpty) const Divider(),
                for (final p in ps)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      Expanded(
                        child: Text('${DateFormat('dd/MM/yyyy').format(p.date)} · ${moyensPaiement[p.moyen]}${p.reference.isEmpty ? '' : ' (${p.reference})'}',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(euros(p.montant), style: const TextStyle(fontWeight: FontWeight.w900)),
                      IconButton(tooltip: 'Reçu PDF', icon: const Icon(Icons.receipt_long_outlined, size: 20), onPressed: () => _recu(context, p)),
                      IconButton(tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline, size: 20, color: Couleurs.erreur), onPressed: () => _supprimer(context, p)),
                    ]),
                  ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(onPressed: () => _ajouter(context), icon: const Icon(Icons.add), label: const Text('Ajouter un paiement')),
                  OutlinedButton.icon(onPressed: () => _attestation(context), icon: const Icon(Icons.description_outlined), label: const Text('Attestation PDF')),
                ]),
              ]),
            ),
          );
        },
      );
}

class _DialoguePaiement extends StatefulWidget {
  final Inscription inscription;
  final double reste;
  const _DialoguePaiement({required this.inscription, required this.reste});
  @override
  State<_DialoguePaiement> createState() => _DialoguePaiementState();
}

class _DialoguePaiementState extends State<_DialoguePaiement> {
  late final _montant = TextEditingController(text: widget.reste > 0 ? widget.reste.toStringAsFixed(widget.reste % 1 == 0 ? 0 : 2) : '');
  final _reference = TextEditingController();
  DateTime _date = DateTime.now();
  String _moyen = 'virement';
  bool _envoi = false;
  String? _erreur;

  Future<void> _valider() async {
    final m = double.tryParse(_montant.text.replaceAll(',', '.').replaceAll('€', '').trim());
    if (m == null || m <= 0) {
      setState(() => _erreur = 'Indique un montant valide.');
      return;
    }
    setState(() { _envoi = true; _erreur = null; });
    try {
      final p = await Api.ajouterPaiement(inscriptionId: widget.inscription.id, montant: m, date: _date, moyen: _moyen, reference: _reference.text.trim());
      if (mounted) Navigator.pop(context, p);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Paiement · ${widget.inscription.enfantNom}'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _montant,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Montant reçu (€)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _moyen,
                decoration: const InputDecoration(labelText: 'Moyen de paiement'),
                items: moyensPaiement.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setState(() => _moyen = v ?? _moyen),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text('Reçu le ${DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(_date)}'),
                onPressed: () async {
                  final r = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2024), lastDate: DateTime(2035));
                  if (r != null) setState(() => _date = r);
                },
              ),
              const SizedBox(height: 10),
              TextField(controller: _reference, decoration: const InputDecoration(labelText: 'Référence (n° de chèque, libellé du virement…)')),
              if (_erreur != null) ...[
                const SizedBox(height: 10),
                Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: _envoi ? null : _valider, child: const Text('Enregistrer')),
        ],
      );
}
