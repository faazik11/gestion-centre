import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/documents_pdf.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';

Color couleurDe(String hex) => Color(int.tryParse('FF$hex', radix: 16) ?? 0xFFF6A623);

/// Répartition des enfants d'une session en groupes, avec leurs animateurs.
class EcranGroupes extends StatefulWidget {
  final Donnees donnees;
  const EcranGroupes({super.key, required this.donnees});
  @override
  State<EcranGroupes> createState() => _EcranGroupesState();
}

class _EcranGroupesState extends State<EcranGroupes> {
  Donnees get d => widget.donnees;
  final Set<String> _selection = {};

  List<Inscription> get _enfants =>
      d.inscriptionsSession.where((i) => i.statut != 'refuse').toList()
        ..sort((a, b) => a.enfantNom.toLowerCase().compareTo(b.enfantNom.toLowerCase()));

  List<Inscription> _enfantsDu(String? groupeId) {
    final ids = d.groupesSession.map((g) => g.id).toSet();
    return _enfants.where((i) {
      final g = d.affectations[i.id];
      if (groupeId == null) return g == null || !ids.contains(g);
      return g == groupeId;
    }).toList();
  }

  // ---------------------------------------------------------------- Actions
  Future<void> _deplacer(List<String> inscriptions, String? groupeId) async {
    final avant = Map<String, String>.from(d.affectations);
    for (final i in inscriptions) {
      if (groupeId == null) {
        d.affectations.remove(i);
      } else {
        d.affectations[i] = groupeId;
      }
    }
    setState(() => _selection.removeAll(inscriptions));
    d.groupesModifies();
    try {
      await Api.affecter(inscriptions, groupeId);
    } catch (e) {
      d.affectations = avant;
      d.groupesModifies();
      afficherErreur(context, e);
    }
  }

  Future<void> _choisirDestination(List<String> inscriptions, {String? groupeActuel, bool depuisNonRepartis = false}) async {
    final groupes = d.groupesSession;
    final titre = inscriptions.length == 1
        ? 'Déplacer ${d.inscriptions.firstWhere((i) => i.id == inscriptions.first).enfantNom}'
        : 'Déplacer ${inscriptions.length} enfants';
    final choix = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(titre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
          for (final g in groupes)
            ListTile(
              enabled: g.id != groupeActuel,
              leading: CircleAvatar(backgroundColor: couleurDe(g.couleur), radius: 10),
              title: Text(g.nom, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${_enfantsDu(g.id).length} enfant(s)${g.animateurs.isEmpty ? '' : ' · ${g.animateurs.map(d.nomMembre).join(', ')}'}'),
              trailing: g.id == groupeActuel ? const Text('actuel') : null,
              onTap: () => Navigator.pop(c, g.id),
            ),
          if (!depuisNonRepartis)
            ListTile(
              leading: const Icon(Icons.remove_circle_outline),
              title: const Text('Retirer du groupe (non réparti)'),
              onTap: () => Navigator.pop(c, '__aucun__'),
            ),
          if (groupes.isEmpty)
            const Padding(padding: EdgeInsets.all(20), child: Text('Crée d\'abord un groupe.')),
        ]),
      ),
    );
    if (choix == null) return;
    await _deplacer(inscriptions, choix == '__aucun__' ? null : choix);
  }

  void _imprimer(Groupe? g, {bool tous = false}) {
    final enfants = tous ? _enfants : _enfantsDu(g?.id);
    final titre = tous ? 'Tous les enfants · ${d.sessionChoisie}' : g == null ? 'Enfants non répartis' : 'Groupe ${g.nom}';
    final sousTitre = [
      if (!tous && g != null && g.animateurs.isNotEmpty) 'Animateurs : ${g.animateurs.map(d.nomMembre).join(', ')}',
      '${enfants.length} enfant(s)',
      d.sessionChoisie ?? '',
    ].where((x) => x.isNotEmpty).join('  ·  ');
    DocumentsPdf.apercu(context, titre, 'Liste-${titre.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.pdf',
        () => ListesPdf.listeGroupe(titre: titre, sousTitre: sousTitre, enfants: enfants));
  }

  Future<void> _editerGroupe([Groupe? g]) async {
    final r = await showDialog<bool>(context: context, builder: (_) => _DialogueGroupe(donnees: d, groupe: g));
    if (r == true) d.groupesModifies();
  }

  // ---------------------------------------------------------------- Affichage
  Widget _enfant(Inscription i, Groupe? groupe, bool large) {
    final selectionne = _selection.contains(i.id);
    final tuile = Material(
      color: selectionne ? const Color(0xFFFFF1D6) : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: d.estAdmin ? () => _choisirDestination([i.id], groupeActuel: groupe?.id, depuisNonRepartis: groupe == null) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(children: [
            if (d.estAdmin)
              Checkbox(
                value: selectionne,
                visualDensity: VisualDensity.compact,
                onChanged: (v) => setState(() => v == true ? _selection.add(i.id) : _selection.remove(i.id)),
              )
            else
              const SizedBox(width: 8),
            Expanded(child: Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
            if (i.alerteSante) const Padding(padding: EdgeInsets.only(left: 4), child: Text('⚠️')),
            if (i.ageTexte.isNotEmpty)
              Padding(padding: const EdgeInsets.only(left: 6), child: Text(i.ageTexte, style: const TextStyle(color: Couleurs.gris, fontSize: 12))),
            if (d.estAdmin && large) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.drag_indicator, size: 16, color: Couleurs.gris)),
          ]),
        ),
      ),
    );
    if (!d.estAdmin || !large) return tuile;
    final ids = selectionne && _selection.length > 1 ? _selection.toList() : [i.id];
    return Draggable<List<String>>(
      data: ids,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Text(ids.length == 1 ? i.enfantNom : '${ids.length} enfants', style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
      childWhenDragging: Opacity(opacity: .35, child: tuile),
      child: tuile,
    );
  }

  Widget _carte(Groupe? g, bool large) {
    final enfants = _enfantsDu(g?.id);
    final couleur = g == null ? Couleurs.gris : couleurDe(g.couleur);
    final carte = Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Container(height: 6, color: couleur),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
          child: Row(children: [
            Expanded(
              child: Text(g?.nom ?? 'Non répartis', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            ),
            Pastille('${enfants.length}', fond: couleur.withValues(alpha: .15), couleur: Couleurs.encre),
            if (enfants.isNotEmpty) IconButton(tooltip: 'Liste imprimable', icon: const Icon(Icons.print_outlined, size: 20), onPressed: () => _imprimer(g)),
            if (g != null && d.estAdmin) IconButton(tooltip: 'Modifier le groupe', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _editerGroupe(g)),
          ]),
        ),
        if (g != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: g.animateurs.isEmpty
                ? const Text('Aucun animateur', style: TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700, fontSize: 13))
                : Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final a in g.animateurs) Pastille('👤 ${d.nomMembre(a)}', fond: const Color(0xFFE3ECF7)),
                  ]),
          ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(6),
          child: enfants.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(g == null ? 'Tous les enfants sont répartis 👍' : (d.estAdmin ? (large ? 'Glisse des enfants ici' : 'Aucun enfant') : 'Aucun enfant'),
                      textAlign: TextAlign.center, style: const TextStyle(color: Couleurs.gris)),
                )
              : Column(children: [for (final i in enfants) Padding(padding: const EdgeInsets.only(bottom: 2), child: _enfant(i, g, large))]),
        ),
      ]),
    );
    if (!d.estAdmin || !large) return carte;
    return DragTarget<List<String>>(
      onWillAcceptWithDetails: (det) => det.data.any((id) => d.affectations[id] != g?.id),
      onAcceptWithDetails: (det) => _deplacer(det.data, g?.id),
      builder: (context, candidats, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: candidats.isNotEmpty ? couleur : Colors.transparent, width: 3),
        ),
        child: carte,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          if (d.sessionChoisie == null) {
            return const MessageCentre(icone: Icons.event, texte: 'Choisis une session en haut pour voir ses groupes.');
          }
          final large = MediaQuery.sizeOf(context).width >= 900;
          final groupes = d.groupesSession;
          final nonRepartis = _enfantsDu(null);
          final cartes = <Widget>[
            if (nonRepartis.isNotEmpty || groupes.isEmpty) _carte(null, large),
            for (final g in groupes) _carte(g, large),
          ];

          return Column(children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(children: [
                    Expanded(
                      child: Text('Groupes · ${d.sessionChoisie}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    ),
                    IconButton(tooltip: 'Liste imprimable de tous les enfants', icon: const Icon(Icons.print_outlined), onPressed: () => _imprimer(null, tous: true)),
                    if (d.estAdmin) FilledButton.icon(onPressed: () => _editerGroupe(), icon: const Icon(Icons.add), label: const Text('Nouveau groupe')),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    d.estAdmin
                        ? (large
                            ? 'Glisse un enfant vers un groupe, ou clique dessus pour choisir. Coche plusieurs enfants pour les déplacer ensemble.'
                            : 'Touche un enfant pour le changer de groupe. Coche plusieurs enfants pour les déplacer ensemble.')
                        : 'Répartition des enfants et animateurs de chaque groupe.',
                    style: const TextStyle(color: Couleurs.gris, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  if (large)
                    Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.start, children: [
                      for (final c in cartes) SizedBox(width: 320, child: c),
                    ])
                  else
                    for (final c in cartes) Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
                ],
              ),
            ),
            if (_selection.isNotEmpty)
              Material(
                elevation: 8,
                color: Colors.white,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(children: [
                      Expanded(child: Text('${_selection.length} enfant(s) sélectionné(s)', style: const TextStyle(fontWeight: FontWeight.w800))),
                      TextButton(onPressed: () => setState(_selection.clear), child: const Text('Annuler')),
                      const SizedBox(width: 6),
                      FilledButton.icon(
                        onPressed: () => _choisirDestination(_selection.toList()),
                        icon: const Icon(Icons.drive_file_move_outline),
                        label: const Text('Déplacer vers…'),
                      ),
                    ]),
                  ),
                ),
              ),
          ]);
        },
      );
}

/// Création / modification d'un groupe.
class _DialogueGroupe extends StatefulWidget {
  final Donnees donnees;
  final Groupe? groupe;
  const _DialogueGroupe({required this.donnees, this.groupe});
  @override
  State<_DialogueGroupe> createState() => _DialogueGroupeState();
}

class _DialogueGroupeState extends State<_DialogueGroupe> {
  Donnees get d => widget.donnees;
  late final _nom = TextEditingController(text: widget.groupe?.nom ?? '');
  late String _couleur = widget.groupe?.couleur ?? couleursGroupes[d.groupesSession.length % couleursGroupes.length];
  late final Set<String> _animateurs = {...?widget.groupe?.animateurs};
  bool _envoi = false;
  String? _erreur;

  Future<void> _valider() async {
    final nom = _nom.text.trim();
    if (nom.isEmpty) {
      setState(() => _erreur = 'Donne un nom au groupe.');
      return;
    }
    setState(() { _envoi = true; _erreur = null; });
    try {
      final g = widget.groupe;
      if (g == null) {
        final n = await Api.creerGroupe(d.sessionChoisie!, nom, _couleur, d.groupesSession.length, _animateurs.toList());
        d.groupes.add(n);
      } else {
        g
          ..nom = nom
          ..couleur = _couleur
          ..animateurs = _animateurs.toList();
        await Api.modifierGroupe(g);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _supprimer() async {
    final g = widget.groupe!;
    final ok = await confirmer(context, 'Supprimer le groupe', 'Supprimer « ${g.nom} » ? Ses enfants repasseront dans « Non répartis ».',
        bouton: 'Supprimer', danger: true);
    if (!ok) return;
    try {
      await Api.supprimerGroupe(g.id);
      d.groupes.removeWhere((x) => x.id == g.id);
      d.affectations.removeWhere((_, v) => v == g.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final equipe = d.membres.where((m) => m.actif).toList();
    return AlertDialog(
      title: Text(widget.groupe == null ? 'Nouveau groupe' : 'Modifier le groupe'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: _nom, autofocus: widget.groupe == null, decoration: const InputDecoration(labelText: 'Nom (ex. Les 6-8 ans, Les Lions…)')),
            const SizedBox(height: 14),
            const Text('Couleur', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final c in couleursGroupes)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _couleur = c),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: couleurDe(c),
                    child: _couleur == c ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            const Text('Animateur(s) du groupe', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (equipe.isEmpty)
              const Text('Ajoute d\'abord des membres dans l\'onglet Équipe.', style: TextStyle(color: Couleurs.gris))
            else
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in equipe)
                  FilterChip(
                    label: Text(m.nom.isEmpty ? m.email : m.nom),
                    selected: _animateurs.contains(m.userId),
                    onSelected: (v) => setState(() => v ? _animateurs.add(m.userId) : _animateurs.remove(m.userId)),
                  ),
              ]),
            if (_erreur != null) ...[
              const SizedBox(height: 10),
              Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
      actions: [
        if (widget.groupe != null)
          TextButton(onPressed: _supprimer, style: TextButton.styleFrom(foregroundColor: Couleurs.erreur), child: const Text('Supprimer')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _valider, child: Text(widget.groupe == null ? 'Créer' : 'Enregistrer')),
      ],
    );
  }
}
