import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/documents_pdf.dart';
import '../services/donnees.dart';
import '../services/exports.dart';
import '../widgets/commun.dart';
import 'fiche.dart';
import 'groupes.dart' show couleurDe;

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
  String? _groupe; // null = tous les enfants
  bool _groupeInitialise = false;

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
        .where((i) => _groupe == null || d.affectations[i.id] == _groupe)
        .where((i) => q.isEmpty || i.enfantNom.toLowerCase().contains(q))
        .toList();
  }

  /// Présent / Absent ; un second appui sur le même bouton annule.
  Future<void> _pointer(Inscription i, Presence? p, String statut) async {
    try {
      if (p != null && p.statut == statut) {
        await Api.effacerPresence(p);
      } else {
        await Api.enregistrerPresence(Presence(
          inscriptionId: i.id,
          jour: _jour!,
          statut: statut,
          arrivee: statut == 'present' ? heureMaintenant() : null,
        ));
      }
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
    final groupe = d.groupeDe(i);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(children: [
          if (groupe != null)
            Container(width: 6, height: 36, margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(color: couleurDe(groupe.couleur), borderRadius: BorderRadius.circular(3))),
          Expanded(
            child: InkWell(
              onTap: () => _voirFiche(i),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w800)),
              Wrap(spacing: 4, runSpacing: 2, children: [
                if (i.ageTexte.isNotEmpty) Text(i.ageTexte, style: const TextStyle(color: Couleurs.gris, fontSize: 12)),
                if (_groupe == null && groupe != null) Text('· ${groupe.nom}', style: const TextStyle(color: Couleurs.gris, fontSize: 12)),
                if (i.alerteSante) const Pastille('⚠️ Santé', fond: Color(0xFFFDE4E4), couleur: Color(0xFFAA3333)),
              ]),
            ]),
            ),
          ),
          _bouton('Présent', p?.statut == 'present', Couleurs.menthe, () => _pointer(i, p, 'present')),
          _bouton('Absent', p?.statut == 'absent', Couleurs.erreur, () => _pointer(i, p, 'absent')),
        ]),
      ),
    );
  }

  void _voirFiche(Inscription i) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(appBar: AppBar(title: Text(i.enfantNom)), body: FicheInscription(inscription: i, donnees: d)),
    ));
  }

  Widget _filtreGroupes() {
    final groupes = d.groupesSession;
    if (groupes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(label: const Text('Tous les groupes'), selected: _groupe == null, onSelected: (_) => setState(() => _groupe = null)),
          ),
          for (final g in groupes)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                avatar: CircleAvatar(backgroundColor: couleurDe(g.couleur), radius: 6),
                label: Text(g.nom),
                selected: _groupe == g.id,
                onSelected: (_) => setState(() => _groupe = g.id),
              ),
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
            _groupeInitialise = false;
          }
          if (!_groupeInitialise) {
            _groupeInitialise = true;
            final miens = d.mesGroupes(Api.utilisateur?.id);
            _groupe = miens.length == 1 ? miens.first.id : null;
          }
          if (_groupe != null && !d.groupesSession.any((g) => g.id == _groupe)) _groupe = null;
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
                  IconButton(
                    tooltip: 'Feuille d\'appel papier',
                    icon: const Icon(Icons.print_outlined),
                    onPressed: () {
                      String? nomGroupe;
                      for (final g in d.groupesSession) {
                        if (g.id == _groupe) nomGroupe = g.nom;
                      }
                      final titre = 'Feuille d\'appel · ${s.nom}${nomGroupe == null ? '' : ' · $nomGroupe'}';
                      final enfants = d.inscriptionsSession
                          .where((i) => i.statut != 'refuse' && (_groupe == null || d.affectations[i.id] == _groupe))
                          .toList()
                        ..sort((a, b) => a.enfantNom.toLowerCase().compareTo(b.enfantNom.toLowerCase()));
                      DocumentsPdf.apercu(context, titre, 'Feuille-appel.pdf', () => ListesPdf.feuilleAppel(titre: titre, jours: s.jours, enfants: enfants));
                    },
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
                _filtreGroupes(),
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
                  final idsSession = d.inscriptionsSession
                      .where((i) => i.statut != 'refuse' && (_groupe == null || d.affectations[i.id] == _groupe))
                      .map((i) => i.id)
                      .toSet();
                  final presents = pres.values.where((p) => p.statut == 'present' && idsSession.contains(p.inscriptionId)).length;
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
                        child: Text('Astuce : appuie de nouveau sur le même bouton pour annuler.',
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
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.table_view),
            label: const Text('Copier pour Excel'),
            onPressed: () async {
              final pres = await Api.presencesEntre(session.debut, session.fin);
              final parCle = {for (final p in pres) '${p.inscriptionId}|${jourIso(p.jour)}': p};
              final jours = session.jours;
              if (!context.mounted) return;
              copierTableau(
                context,
                ['Enfant', for (final j in jours) jourCourt(j), 'Jours de présence'],
                [
                  for (final e in enfants)
                    [
                      e.enfantNom,
                      for (final j in jours)
                        switch (parCle['${e.id}|${jourIso(j)}']?.statut) { 'present' => 'Présent', 'absent' => 'Absent', 'excuse' => 'Excusé', _ => '' },
                      '${jours.where((j) => parCle['${e.id}|${jourIso(j)}']?.statut == 'present').length}',
                    ],
                ],
                quoi: 'Récap des présences',
              );
            },
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
        ],
      );
}
