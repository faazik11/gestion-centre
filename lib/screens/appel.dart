import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';

/// Appel du jour : présences, arrivées et départs.
class EcranAppel extends StatefulWidget {
  final Donnees donnees;
  const EcranAppel({super.key, required this.donnees});
  @override
  State<EcranAppel> createState() => _EcranAppelState();
}

class _EcranAppelState extends State<EcranAppel> {
  Donnees get d => widget.donnees;
  DateTime? _jour;
  String _recherche = '';
  String? _sessionVue;

  DateTime _aujourdhui() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime _jourParDefaut(SessionCentre s) {
    final a = _aujourdhui();
    if (!a.isBefore(s.debut) && !a.isAfter(s.fin)) return a;
    return a.isBefore(s.debut) ? s.debut : s.fin;
  }

  List<Inscription> _enfants() {
    final q = _recherche.toLowerCase().trim();
    return d.inscriptionsSession
        .where((i) => i.statut != 'refuse')
        .where((i) => q.isEmpty || i.enfantNom.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _pointer(Inscription i, Presence? p, String statut) async {
    final n = Presence(
      inscriptionId: i.id,
      jour: _jour!,
      statut: statut,
      arrivee: statut == 'present' ? (p?.arrivee ?? heureMaintenant()) : null,
      depart: statut == 'present' ? p?.depart : null,
      recuperePar: statut == 'present' ? (p?.recuperePar ?? '') : '',
      note: p?.note ?? '',
    );
    try {
      if (p != null && p.statut == statut && statut != 'present') {
        await Api.effacerPresence(p); // second appui = annuler
      } else {
        await Api.enregistrerPresence(n);
      }
    } catch (e) {
      afficherErreur(context, e);
    }
  }

  Future<void> _depart(Inscription i, Presence p) async {
    final choix = await showDialog<String>(context: context, builder: (_) => _DialogueDepart(inscription: i));
    if (choix == null) return;
    p
      ..depart = heureMaintenant()
      ..recuperePar = choix;
    try {
      await Api.enregistrerPresence(p);
    } catch (e) {
      afficherErreur(context, e);
    }
  }

  Future<void> _annulerDepart(Presence p) async {
    p
      ..depart = null
      ..recuperePar = '';
    try {
      await Api.enregistrerPresence(p);
    } catch (e) {
      afficherErreur(context, e);
    }
  }

  Future<void> _recap(SessionCentre s) async {
    showDialog(context: context, builder: (_) => _DialogueRecap(session: s, enfants: d.inscriptionsSession.where((i) => i.statut != 'refuse').toList()));
  }

  Widget _bouton(String libelle, bool actif, Color couleur, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Material(
          color: actif ? couleur : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: actif ? couleur : Couleurs.ligne, width: 2)),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(libelle, style: TextStyle(fontWeight: FontWeight.w800, color: actif ? Colors.white : Couleurs.encre, fontSize: 13)),
            ),
          ),
        ),
      );

  Widget _ligne(Inscription i, Presence? p) {
    final present = p?.statut == 'present';
    final parti = present && p!.depart != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.enfantNom, style: TextStyle(fontWeight: FontWeight.w800, decoration: parti ? TextDecoration.lineThrough : null)),
                Wrap(spacing: 4, runSpacing: 2, children: [
                  if (i.ageTexte.isNotEmpty) Text(i.ageTexte, style: const TextStyle(color: Couleurs.gris, fontSize: 12)),
                  if (i.alerteSante) const Pastille('⚠️ Santé', fond: Color(0xFFFDE4E4), couleur: Color(0xFFAA3333)),
                  if (i.statut == 'en_attente') Pastille.statut('en_attente'),
                  if (i.data['mange_sur_place'] == 'Oui') const Pastille('🍽️ Mange'),
                ]),
              ]),
            ),
            _bouton('Présent', present, Couleurs.menthe, () => _pointer(i, p, 'present')),
            _bouton('Absent', p?.statut == 'absent', Couleurs.erreur, () => _pointer(i, p, 'absent')),
            _bouton('Excusé', p?.statut == 'excuse', Couleurs.soleil, () => _pointer(i, p, 'excuse')),
          ]),
          if (present)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Text('Arrivé à ${heureCourte(p!.arrivee)}', style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700, fontSize: 13)),
                const Spacer(),
                if (!parti)
                  OutlinedButton.icon(
                    onPressed: () => _depart(i, p!),
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Départ'),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
                  )
                else
                  Flexible(
                    child: InkWell(
                      onLongPress: () => _annulerDepart(p!),
                      child: Text('Parti à ${heureCourte(p!.depart)} · ${p.recuperePar}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: Couleurs.menthe, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final s = d.session;
          if (s == null) {
            return MessageCentre(
              icone: Icons.event_busy,
              texte: d.sessionChoisie == null
                  ? 'Choisis une session en haut pour faire l\'appel.'
                  : 'La session « ${d.sessionChoisie} » n\'a pas encore de dates.\n${d.estAdmin ? 'Ajoute-les dans l\'onglet Sessions.' : 'Demande à l\'administrateur de les ajouter.'}',
            );
          }
          if (_sessionVue != s.nom || _jour == null || _jour!.isBefore(s.debut) || _jour!.isAfter(s.fin)) {
            _sessionVue = s.nom;
            _jour = _jourParDefaut(s);
          }
          final jour = _jour!;
          final enfants = _enfants();

          return Column(children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(jourLong(jour)[0].toUpperCase() + jourLong(jour).substring(1),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  ),
                  TextButton.icon(onPressed: () => _recap(s), icon: const Icon(Icons.table_chart_outlined), label: const Text('Récap')),
                ]),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final j in s.jours)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(jourCourt(j) + (j == _aujourdhui() ? ' •' : '')),
                          selected: j == jour,
                          onSelected: (_) => setState(() => _jour = j),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: StreamBuilder<List<Presence>>(
                key: ValueKey(jourIso(jour)),
                stream: Api.presencesDuJour(jour),
                builder: (context, snap) {
                  if (snap.hasError) return MessageCentre(icone: Icons.cloud_off, texte: messageErreur(snap.error!));
                  final pres = {for (final p in snap.data ?? const <Presence>[]) p.inscriptionId: p};
                  final idsSession = d.inscriptionsSession.where((i) => i.statut != 'refuse').map((i) => i.id).toSet();
                  final presents = pres.values.where((p) => p.statut == 'present' && idsSession.contains(p.inscriptionId)).length;
                  final partis = pres.values.where((p) => p.statut == 'present' && p.depart != null && idsSession.contains(p.inscriptionId)).length;
                  final absents = pres.values.where((p) => p.statut != 'present' && idsSession.contains(p.inscriptionId)).length;
                  final restants = idsSession.length - pres.keys.where(idsSession.contains).length;

                  Widget compteur(String n, String t, Color c) => Expanded(
                        child: Column(children: [
                          Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: c)),
                          Text(t, style: const TextStyle(fontSize: 12, color: Couleurs.gris, fontWeight: FontWeight.w700)),
                        ]),
                      );

                  return ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            compteur('$presents', 'Présents', Couleurs.menthe),
                            compteur('$absents', 'Absents', Couleurs.erreur),
                            compteur('$restants', 'À pointer', Couleurs.soleil),
                            compteur('${presents - partis}', 'Sur place', Couleurs.encre),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        decoration: const InputDecoration(hintText: 'Rechercher un enfant', prefixIcon: Icon(Icons.search), isDense: true),
                        onChanged: (v) => setState(() => _recherche = v),
                      ),
                      const SizedBox(height: 10),
                      if (enfants.isEmpty)
                        const MessageCentre(icone: Icons.child_care, texte: 'Aucun enfant inscrit pour cette session.')
                      else
                        for (final i in enfants) Padding(padding: const EdgeInsets.only(bottom: 8), child: _ligne(i, pres[i.id])),
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: Text('Astuce : appuie de nouveau sur « Absent » ou « Excusé » pour annuler. Appui long sur « Parti à… » pour annuler un départ.',
                            textAlign: TextAlign.center, style: TextStyle(color: Couleurs.gris, fontSize: 12)),
                      ),
                    ],
                  );
                },
              ),
            ),
          ]);
        },
      );
}

/// Choix de la personne qui récupère l'enfant.
class _DialogueDepart extends StatefulWidget {
  final Inscription inscription;
  const _DialogueDepart({required this.inscription});
  @override
  State<_DialogueDepart> createState() => _DialogueDepartState();
}

class _DialogueDepartState extends State<_DialogueDepart> {
  final _autre = TextEditingController();
  Inscription get i => widget.inscription;

  @override
  Widget build(BuildContext context) {
    final autorises = i.personnesAutorisees;
    return AlertDialog(
      title: Text('Départ de ${i.enfantNom}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Qui récupère l\'enfant ?', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final p in autorises)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton(onPressed: () => Navigator.pop(context, p), child: Align(alignment: Alignment.centerLeft, child: Text(p))),
              ),
            if (i.partSeul)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, 'Parti seul (autorisé)'),
                  icon: const Icon(Icons.directions_walk),
                  label: const Text('Part seul (autorisé par les parents)'),
                ),
              )
            else
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(10)),
                child: const Text('🚸 Cet enfant n\'est PAS autorisé à partir seul.', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF9A6200))),
              ),
            const SizedBox(height: 6),
            TextField(controller: _autre, decoration: const InputDecoration(labelText: 'Autre personne (nom)', isDense: true)),
            const SizedBox(height: 6),
            const Text('⚠️ Une personne absente de la liste n\'a pas été autorisée par les parents : vérifie avant de confier l\'enfant.',
                style: TextStyle(fontSize: 12, color: Couleurs.gris)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          onPressed: () {
            final v = _autre.text.trim();
            if (v.isNotEmpty) Navigator.pop(context, '$v (non listé)');
          },
          child: const Text('Valider l\'autre personne'),
        ),
      ],
    );
  }
}

/// Récapitulatif des présences de la session.
class _DialogueRecap extends StatelessWidget {
  final SessionCentre session;
  final List<Inscription> enfants;
  const _DialogueRecap({required this.session, required this.enfants});

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Présences · ${session.nom}'),
        content: SizedBox(
          width: 720,
          height: 480,
          child: FutureBuilder<List<Presence>>(
            future: Api.presencesEntre(session.debut, session.fin),
            builder: (context, snap) {
              if (snap.hasError) return Text(messageErreur(snap.error!));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final parCle = {for (final p in snap.data!) '${p.inscriptionId}|${jourIso(p.jour)}': p};
              final jours = session.jours;
              String marque(Presence? p) => p == null ? '·' : p.statut == 'present' ? '✓' : p.statut == 'absent' ? '✗' : 'E';
              return SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: 14,
                    headingRowHeight: 40,
                    dataRowMinHeight: 34,
                    dataRowMaxHeight: 40,
                    columns: [
                      const DataColumn(label: Text('Enfant', style: TextStyle(fontWeight: FontWeight.w800))),
                      for (final j in jours) DataColumn(label: Text(jourCourt(j))),
                      const DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.w800)), numeric: true),
                    ],
                    rows: [
                      for (final e in enfants)
                        DataRow(cells: [
                          DataCell(Text(e.enfantNom)),
                          for (final j in jours) DataCell(Center(child: Text(marque(parCle['${e.id}|${jourIso(j)}'])))),
                          DataCell(Text('${jours.where((j) => parCle['${e.id}|${jourIso(j)}']?.statut == 'present').length}')),
                        ]),
                      DataRow(cells: [
                        const DataCell(Text('Présents', style: TextStyle(fontWeight: FontWeight.w800))),
                        for (final j in jours)
                          DataCell(Center(
                              child: Text('${enfants.where((e) => parCle['${e.id}|${jourIso(j)}']?.statut == 'present').length}',
                                  style: const TextStyle(fontWeight: FontWeight.w800)))),
                        const DataCell(Text('')),
                      ]),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
      );
}
