import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';
import 'groupes.dart' show couleurDe;

/// Page d'accueil : les chiffres et infos clés du jour.
class EcranTableauDeBord extends StatelessWidget {
  final Donnees donnees;
  final void Function(String section) allerA;
  const EcranTableauDeBord({super.key, required this.donnees, required this.allerA});

  Donnees get d => donnees;

  DateTime get _auj {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _centreOuvertAujourdhui {
    final s = d.session;
    return s != null && !_auj.isBefore(s.debut) && !_auj.isAfter(s.fin);
  }

  /// Enfants « suivis » : toute la session (responsable) ou ses groupes (animateur).
  List<Inscription> get _enfants {
    final base = d.inscriptionsSession.where((i) => i.statut != 'refuse');
    if (d.estAdmin) return base.toList();
    final mes = d.mesGroupes(Api.utilisateur?.id).map((g) => g.id).toSet();
    if (mes.isEmpty) return base.toList();
    return base.where((i) => mes.contains(d.affectations[i.id])).toList();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final prenom = _prenom();
          final s = d.session;
          return StreamBuilder<List<Presence>>(
            stream: Api.presencesDuJour(_auj),
            builder: (context, snap) {
              final pres = {for (final p in snap.data ?? const <Presence>[]) p.inscriptionId: p};
              return LayoutBuilder(builder: (context, c) {
                final deuxColonnes = c.maxWidth >= 1100;
                final colonneGauche = <Widget>[_programme(context), _appelParGroupe(pres)];
                final colonneDroite = <Widget>[
                  if (d.estAdmin) _paiementsEnAttente(),
                  _alertesSante(),
                  if (d.estAdmin) _dernieresInscriptions(),
                ];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
                  children: [
                    Text('Bonjour$prenom 👋', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Couleurs.encre)),
                    const SizedBox(height: 2),
                    Text(
                      '${_majuscule(jourLong(_auj))} · ${s == null ? (d.sessionChoisie ?? 'Aucune session') : _centreOuvertAujourdhui ? 'Session ${s.nom}' : _texteHorsSession(s)}',
                      style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 22),
                    _indicateurs(pres, c.maxWidth),
                    const SizedBox(height: 22),
                    if (deuxColonnes)
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 3, child: Column(children: _espacer(colonneGauche))),
                        const SizedBox(width: 20),
                        Expanded(flex: 2, child: Column(children: _espacer(colonneDroite))),
                      ])
                    else
                      Column(children: _espacer([...colonneGauche, ...colonneDroite])),
                  ],
                );
              });
            },
          );
        },
      );

  String _prenom() {
    final m = d.membre(Api.utilisateur?.id ?? '');
    final nom = (m?.nom ?? '').trim();
    return nom.isEmpty ? '' : ' ${nom.split(' ').first}';
  }

  String _texteHorsSession(SessionCentre s) =>
      _auj.isBefore(s.debut) ? 'la session ${s.nom} commence le ${jourLong(s.debut)}' : 'la session ${s.nom} est terminée';

  static String _majuscule(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static List<Widget> _espacer(List<Widget> l) => [
        for (var k = 0; k < l.length; k++) ...[if (k > 0) const SizedBox(height: 20), l[k]],
      ];

  // ---------------------------------------------------------------- Indicateurs
  Widget _indicateurs(Map<String, Presence> pres, double largeur) {
    final enfants = _enfants;
    final ids = enfants.map((i) => i.id).toSet();
    final presents = pres.values.where((p) => p.statut == 'present' && ids.contains(p.inscriptionId)).length;
    final pointes = pres.keys.where(ids.contains).length;
    final valides = enfants.where((i) => i.statut == 'valide').length;
    final sante = enfants.where((i) => i.alerteSante).length;

    final tuiles = <Widget>[
      _Tuile(
        icone: Icons.child_care,
        couleur: Couleurs.encre,
        titre: d.estAdmin ? 'Enfants inscrits' : 'Mes enfants',
        valeur: '${enfants.length}',
        detail: d.estAdmin ? '$valides validé(s) · ${enfants.length - valides} en attente' : '${d.mesGroupes(Api.utilisateur?.id).map((g) => g.nom).join(', ')}',
        onTap: () => allerA(d.estAdmin ? 'Inscriptions' : 'Groupes'),
      ),
      _Tuile(
        icone: Icons.how_to_reg,
        couleur: Couleurs.menthe,
        titre: 'Présents aujourd\'hui',
        valeur: _centreOuvertAujourdhui ? '$presents' : '—',
        detail: _centreOuvertAujourdhui ? '${enfants.length - pointes} encore à pointer' : 'Centre fermé aujourd\'hui',
        progression: _centreOuvertAujourdhui && enfants.isNotEmpty ? pointes / enfants.length : null,
        onTap: () => allerA('Appel'),
      ),
      if (d.estAdmin) _tuilePaiements(enfants),
      _Tuile(
        icone: Icons.health_and_safety,
        couleur: Couleurs.corail,
        titre: 'À surveiller',
        valeur: '$sante',
        detail: 'allergie, traitement ou antécédent',
        onTap: null,
      ),
    ];
    final parLigne = largeur >= 1100 ? tuiles.length : largeur >= 700 ? 2 : 1;
    final lignes = <Widget>[];
    for (var k = 0; k < tuiles.length; k += parLigne) {
      final morceau = tuiles.sublist(k, (k + parLigne).clamp(0, tuiles.length));
      lignes.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var j = 0; j < parLigne; j++) ...[
            if (j > 0) const SizedBox(width: 14),
            Expanded(child: j < morceau.length ? morceau[j] : const SizedBox()),
          ],
        ]),
      ));
    }
    return Column(children: _espacerPetit(lignes));
  }

  static List<Widget> _espacerPetit(List<Widget> l) => [
        for (var k = 0; k < l.length; k++) ...[if (k > 0) const SizedBox(height: 14), l[k]],
      ];

  Widget _tuilePaiements(List<Inscription> enfants) {
    final attendu = enfants.fold(0.0, (t, i) => t + d.du(i));
    final reste = enfants.fold(0.0, (t, i) => t + d.reste(i));
    final encaisse = attendu - reste;
    return _Tuile(
      icone: Icons.euro,
      couleur: Couleurs.soleil,
      titre: 'Paiements',
      valeur: euros(encaisse),
      detail: 'sur ${euros(attendu)} · reste ${euros(reste)}',
      progression: attendu > 0 ? encaisse / attendu : null,
      onTap: () => allerA('Paiements'),
    );
  }

  // ---------------------------------------------------------------- Blocs
  Widget _programme(BuildContext context) {
    final jour = _centreOuvertAujourdhui ? _auj : (d.session?.debut ?? _auj);
    final mes = d.mesGroupes(Api.utilisateur?.id).map((g) => g.id).toSet();
    final acts = d.activitesDu(jour).where((a) {
      if (d.estAdmin || mes.isEmpty) return true;
      return a.groupes.isEmpty || a.groupes.any(mes.contains) || a.animateurs.contains(Api.utilisateur?.id);
    }).toList();
    return _Bloc(
      titre: _centreOuvertAujourdhui ? 'Au programme aujourd\'hui' : 'Au programme · ${jourLong(jour)}',
      icone: Icons.calendar_month,
      action: TextButton(onPressed: () => allerA('Planning'), child: const Text('Voir le planning')),
      child: acts.isEmpty
          ? const _Vide('Rien de prévu pour l\'instant.')
          : Column(children: [
              for (final a in acts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 92,
                      child: Text(a.horaires.isNotEmpty ? a.horaires : creneaux[a.creneau]!,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Couleurs.gris, fontSize: 13)),
                    ),
                    Container(width: 4, height: 38, margin: const EdgeInsets.only(right: 10), decoration: BoxDecoration(color: a.sortie ? Couleurs.corail : Couleurs.encre, borderRadius: BorderRadius.circular(2))),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${a.sortie ? '🚌 ' : ''}${a.titre}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(
                          [a.lieu, a.groupes.isEmpty ? 'Tous' : a.groupes.map((id) => d.groupes.where((g) => g.id == id).map((g) => g.nom).join()).join(', '),
                                  if (a.animateurs.isNotEmpty) a.animateurs.map(d.nomMembre).join(', ')]
                              .where((x) => x.isNotEmpty)
                              .join(' · '),
                          style: const TextStyle(color: Couleurs.gris, fontSize: 12.5),
                        ),
                      ]),
                    ),
                  ]),
                ),
            ]),
    );
  }

  Widget _appelParGroupe(Map<String, Presence> pres) {
    final enfants = _enfants;
    final groupes = d.groupesSession.where((g) => enfants.any((i) => d.affectations[i.id] == g.id)).toList();
    final lignes = <(String, Color, List<Inscription>)>[
      for (final g in groupes) (g.nom, couleurDe(g.couleur), enfants.where((i) => d.affectations[i.id] == g.id).toList()),
    ];
    final sansGroupe = enfants.where((i) => !groupes.any((g) => g.id == d.affectations[i.id])).toList();
    if (sansGroupe.isNotEmpty) lignes.add((groupes.isEmpty ? 'Tous les enfants' : 'Sans groupe', Couleurs.gris, sansGroupe));

    return _Bloc(
      titre: 'Appel du jour',
      icone: Icons.how_to_reg,
      action: TextButton(onPressed: () => allerA('Appel'), child: const Text('Faire l\'appel')),
      child: !_centreOuvertAujourdhui
          ? const _Vide('Le centre n\'est pas ouvert aujourd\'hui.')
          : Column(children: [
              for (final (nom, couleur, liste) in lignes) _ligneAppel(nom, couleur, liste, pres),
            ]),
    );
  }

  Widget _ligneAppel(String nom, Color couleur, List<Inscription> liste, Map<String, Presence> pres) {
    final presents = liste.where((i) => pres[i.id]?.statut == 'present').length;
    final absents = liste.where((i) => pres[i.id]?.statut == 'absent').length;
    final aPointer = liste.length - presents - absents;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 5, backgroundColor: couleur),
          const SizedBox(width: 8),
          Expanded(child: Text(nom, style: const TextStyle(fontWeight: FontWeight.w800))),
          Text('$presents présent(s) · $absents absent(s)${aPointer > 0 ? ' · $aPointer à pointer' : ' ✓'}',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: aPointer > 0 ? Couleurs.corail : Couleurs.menthe)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 8,
            child: Row(children: [
              if (presents > 0) Expanded(flex: presents, child: Container(color: Couleurs.menthe)),
              if (absents > 0) Expanded(flex: absents, child: Container(color: Couleurs.erreur)),
              if (aPointer > 0) Expanded(flex: aPointer, child: Container(color: Couleurs.ligne)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _paiementsEnAttente() {
    final liste = _enfants.where((i) => d.reste(i) > 0).toList()..sort((a, b) => d.reste(b).compareTo(d.reste(a)));
    return _Bloc(
      titre: 'Paiements en attente',
      icone: Icons.euro,
      compteur: liste.length,
      action: TextButton(onPressed: () => allerA('Paiements'), child: const Text('Tout voir')),
      child: liste.isEmpty
          ? const _Vide('Tout est réglé 👍')
          : Column(children: [
              for (final i in liste.take(6))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(child: Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                    Pastille(euros(d.reste(i)), fond: const Color(0xFFFDE8E1), couleur: const Color(0xFFB5462C)),
                  ]),
                ),
              if (liste.length > 6) Text('+ ${liste.length - 6} autre(s)', style: const TextStyle(color: Couleurs.gris, fontSize: 12)),
            ]),
    );
  }

  Widget _alertesSante() {
    final liste = _enfants.where((i) => i.alerteSante).toList();
    String detail(Inscription i) => [
          if (i.data['allergies'] == 'Oui') texte(i.data['allergies_details']).isEmpty ? 'Allergie' : texte(i.data['allergies_details']),
          if (i.data['traitement'] == 'Oui') 'Traitement : ${texte(i.data['traitement_details'])}',
          if (i.data['antecedents'] == 'Oui') 'Antécédents',
        ].join(' · ');
    return _Bloc(
      titre: 'À surveiller',
      icone: Icons.health_and_safety,
      compteur: liste.length,
      child: liste.isEmpty
          ? const _Vide('Aucune alerte santé.')
          : Column(children: [
              for (final i in liste)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('⚠️ '),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(detail(i), style: const TextStyle(color: Couleurs.gris, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                ),
            ]),
    );
  }

  Widget _dernieresInscriptions() {
    final liste = [...d.inscriptionsSession]..sort((a, b) => b.creeLe.compareTo(a.creeLe));
    return _Bloc(
      titre: 'Dernières inscriptions',
      icone: Icons.assignment,
      action: TextButton(onPressed: () => allerA('Inscriptions'), child: const Text('Tout voir')),
      child: liste.isEmpty
          ? const _Vide('Aucune inscription.')
          : Column(children: [
              for (final i in liste.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [
                    Expanded(child: Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                    Text(dateHeure(i.creeLe), style: const TextStyle(color: Couleurs.gris, fontSize: 12)),
                    const SizedBox(width: 8),
                    Pastille.statut(i.statut),
                  ]),
                ),
            ]),
    );
  }
}

// ---------------------------------------------------------------- Composants
class _Tuile extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final String titre, valeur, detail;
  final double? progression;
  final VoidCallback? onTap;
  const _Tuile({required this.icone, required this.couleur, required this.titre, required this.valeur, required this.detail, this.progression, this.onTap});

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: couleur.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                  child: Icon(icone, color: couleur, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, color: Couleurs.gris))),
                if (onTap != null) const Icon(Icons.arrow_forward_ios, size: 14, color: Couleurs.gris),
              ]),
              const SizedBox(height: 14),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                  child: Text(valeur, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: couleur == Couleurs.soleil ? Couleurs.encre : couleur))),
              const SizedBox(height: 2),
              Text(detail, style: const TextStyle(color: Couleurs.gris, fontSize: 12.5, fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
              if (progression != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: progression!.clamp(0.0, 1.0).toDouble(), minHeight: 7, color: couleur, backgroundColor: Couleurs.ligne),
                ),
              ],
            ]),
          ),
        ),
      );
}

class _Bloc extends StatelessWidget {
  final String titre;
  final IconData icone;
  final Widget child;
  final Widget? action;
  final int? compteur;
  const _Bloc({required this.titre, required this.icone, required this.child, this.action, this.compteur});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 12, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icone, size: 20, color: Couleurs.encre),
              const SizedBox(width: 8),
              Flexible(child: Text(titre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
              if (compteur != null && compteur! > 0) ...[const SizedBox(width: 8), Pastille('$compteur')],
              const Spacer(),
              if (action != null) action!,
            ]),
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.only(right: 6), child: child),
          ]),
        ),
      );
}

class _Vide extends StatelessWidget {
  final String texte;
  const _Vide(this.texte);
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(texte, style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w600)));
}
