import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';
import 'groupes.dart' show couleurDe;

/// Planning des activités de la session.
class EcranPlanning extends StatefulWidget {
  final Donnees donnees;
  const EcranPlanning({super.key, required this.donnees});
  @override
  State<EcranPlanning> createState() => _EcranPlanningState();
}

class _EcranPlanningState extends State<EcranPlanning> {
  Donnees get d => widget.donnees;
  DateTime? _jour;
  String _filtre = 'tout'; // tout | moi | <groupe_id>
  bool _filtreInitialise = false;
  String? _sessionVue;

  String? get _moi => Api.utilisateur?.id;

  DateTime _aujourdhui() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool _visible(Activite a) {
    if (_filtre == 'tout') return true;
    if (_filtre == 'moi') {
      final mesGroupes = d.mesGroupes(_moi).map((g) => g.id).toSet();
      return a.animateurs.contains(_moi) || a.groupes.isEmpty || a.groupes.any(mesGroupes.contains);
    }
    return a.groupes.isEmpty || a.groupes.contains(_filtre);
  }

  Color _couleur(Activite a) {
    if (a.sortie) return Couleurs.corail;
    if (a.groupes.length == 1) {
      for (final g in d.groupes) {
        if (g.id == a.groupes.first) return couleurDe(g.couleur);
      }
    }
    return Couleurs.encre;
  }

  String _nomsGroupes(Activite a) {
    if (a.groupes.isEmpty) return 'Tous les enfants';
    return a.groupes.map((id) {
      for (final g in d.groupes) {
        if (g.id == id) return g.nom;
      }
      return '?';
    }).join(', ');
  }

  List<Inscription> _enfantsConcernes(Activite a) => d.inscriptionsSession
      .where((i) => i.statut != 'refuse' && (a.groupes.isEmpty || a.groupes.contains(d.affectations[i.id])))
      .toList()
    ..sort((x, y) => x.enfantNom.toLowerCase().compareTo(y.enfantNom.toLowerCase()));

  // ---------------------------------------------------------------- Actions
  Future<void> _editer({Activite? a, DateTime? jour}) async {
    final r = await showDialog<bool>(context: context, builder: (_) => _DialogueActivite(donnees: d, activite: a, jour: jour ?? _jour!));
    if (r == true) d.planningModifie();
  }

  Future<void> _dupliquer(Activite a) async {
    final s = d.session!;
    final choix = await showDialog<Set<DateTime>>(context: context, builder: (_) => _DialogueDuplication(session: s, source: a.jour));
    if (choix == null || choix.isEmpty) return;
    try {
      for (final j in choix) {
        final copie = Activite(
          id: '', session: a.session, jour: j, creneau: a.creneau, heureDebut: a.heureDebut, heureFin: a.heureFin, titre: a.titre,
          lieu: a.lieu, description: a.description, materiel: a.materiel, sortie: a.sortie, groupes: [...a.groupes], animateurs: [...a.animateurs],
        );
        d.activites.add(await Api.enregistrerActivite(copie, nouvelle: true));
      }
      d.planningModifie();
      if (mounted) afficherMessage(context, 'Activité copiée sur ${choix.length} jour(s).');
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  Future<void> _supprimer(Activite a) async {
    if (!await confirmer(context, 'Supprimer l\'activité', 'Supprimer « ${a.titre} » du ${jourLong(a.jour)} ?', bouton: 'Supprimer', danger: true)) return;
    try {
      await Api.supprimerActivite(a.id);
      d.activites.removeWhere((x) => x.id == a.id);
      d.planningModifie();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  void _details(Activite a) {
    final enfants = _enfantsConcernes(a);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        maxChildSize: .95,
        builder: (c, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          children: [
            Row(children: [
              if (a.sortie) const Padding(padding: EdgeInsets.only(right: 8), child: Text('🚌', style: TextStyle(fontSize: 26))),
              Expanded(child: Text(a.titre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 4),
            Text('${jourLong(a.jour)} · ${creneaux[a.creneau]}${a.horaires.isEmpty ? '' : ' · ${a.horaires}'}',
                style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
            if (a.lieu.isNotEmpty) LigneInfo('Lieu', a.lieu),
            LigneInfo('Groupes', _nomsGroupes(a)),
            LigneInfo('Animateurs', a.animateurs.isEmpty ? '—' : a.animateurs.map(d.nomMembre).join(', ')),
            if (a.description.isNotEmpty) LigneInfo('Déroulé', a.description),
            if (a.materiel.isNotEmpty) LigneInfo('Matériel à prévoir', a.materiel),
            TitreSection('Enfants concernés (${enfants.length})'),
            if (enfants.any((i) => i.alerteSante))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFDE4E4), borderRadius: BorderRadius.circular(10)),
                child: Text('⚠️ À surveiller : ${enfants.where((i) => i.alerteSante).map((i) => i.enfantNom).join(', ')}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            if (a.sortie && enfants.any((i) => i.data['droit_image'] != null && texte(i.data['droit_image']).toLowerCase().contains('refuse')))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(10)),
                child: Text('📷 Pas de photos : ${enfants.where((i) => texte(i.data['droit_image']).toLowerCase().contains('refuse')).map((i) => i.enfantNom).join(', ')}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final i in enfants) Chip(label: Text(i.enfantNom), visualDensity: VisualDensity.compact)]),
            if (d.estAdmin) ...[
              const SizedBox(height: 20),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () { Navigator.pop(c); _editer(a: a); }, icon: const Icon(Icons.edit_outlined), label: const Text('Modifier')),
                OutlinedButton.icon(onPressed: () { Navigator.pop(c); _dupliquer(a); }, icon: const Icon(Icons.copy), label: const Text('Copier sur d\'autres jours')),
                TextButton.icon(
                  onPressed: () { Navigator.pop(c); _supprimer(a); },
                  style: TextButton.styleFrom(foregroundColor: Couleurs.erreur),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Supprimer'),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Affichage
  Widget _carte(Activite a, {bool compacte = false}) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _details(a),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 6, color: _couleur(a)),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(compacte ? 8 : 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (a.sortie) const Text('🚌 '),
                      Expanded(child: Text(a.titre, style: TextStyle(fontWeight: FontWeight.w800, fontSize: compacte ? 13 : 15))),
                    ]),
                    if (a.horaires.isNotEmpty || a.lieu.isNotEmpty)
                      Text([a.horaires, a.lieu].where((x) => x.isNotEmpty).join(' · '),
                          style: TextStyle(color: Couleurs.gris, fontSize: compacte ? 11 : 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(_nomsGroupes(a), style: TextStyle(fontSize: compacte ? 11 : 12, fontWeight: FontWeight.w700, color: _couleur(a))),
                    if (a.animateurs.isNotEmpty)
                      Text('👤 ${a.animateurs.map(d.nomMembre).join(', ')}', style: TextStyle(fontSize: compacte ? 11 : 12, color: Couleurs.encre)),
                    if (!compacte && a.materiel.isNotEmpty)
                      Text('🎒 ${a.materiel}', style: const TextStyle(fontSize: 12, color: Couleurs.gris)),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      );

  List<Widget> _jourParCreneau(DateTime jour, {bool compacte = false}) {
    final acts = d.activitesDu(jour).where(_visible).toList();
    final w = <Widget>[];
    for (final c in creneaux.keys) {
      final l = acts.where((a) => a.creneau == c).toList();
      if (l.isEmpty) continue;
      w.add(Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Text(creneaux[c]!.toUpperCase(), style: const TextStyle(fontSize: 12, letterSpacing: .6, fontWeight: FontWeight.w800, color: Couleurs.gris)),
      ));
      for (final a in l) {
        w.add(Padding(padding: const EdgeInsets.only(bottom: 6), child: _carte(a, compacte: compacte)));
      }
    }
    if (w.isEmpty) {
      w.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(d.estAdmin ? 'Rien de prévu' : 'Rien de prévu pour l\'instant', textAlign: TextAlign.center, style: const TextStyle(color: Couleurs.gris)),
      ));
    }
    return w;
  }

  Widget _filtres() {
    final groupes = d.groupesSession;
    final options = <String, String>{
      'tout': 'Tout le centre',
      if (d.mesGroupes(_moi).isNotEmpty || d.activites.any((a) => a.animateurs.contains(_moi))) 'moi': 'Mes activités',
      for (final g in groupes) g.id: g.nom,
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final e in options.entries)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(label: Text(e.value), selected: _filtre == e.key, onSelected: (_) => setState(() => _filtre = e.key)),
          ),
      ]),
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
                  ? 'Choisis une session en haut pour voir son planning.'
                  : 'La session « ${d.sessionChoisie} » n\'a pas encore de dates.',
            );
          }
          if (_sessionVue != s.nom || _jour == null || _jour!.isBefore(s.debut) || _jour!.isAfter(s.fin)) {
            _sessionVue = s.nom;
            final a = _aujourdhui();
            _jour = (!a.isBefore(s.debut) && !a.isAfter(s.fin)) ? a : s.debut;
          }
          if (!_filtreInitialise) {
            _filtreInitialise = true;
            if (!d.estAdmin && d.mesGroupes(_moi).isNotEmpty) _filtre = 'moi';
          }
          final large = MediaQuery.sizeOf(context).width >= 1100;
          final jours = s.jours;

          final entete = Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Planning · ${s.nom}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
                if (d.estAdmin) FilledButton.icon(onPressed: () => _editer(), icon: const Icon(Icons.add), label: const Text('Activité')),
              ]),
              const SizedBox(height: 8),
              _filtres(),
              if (!large) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final j in jours)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(jourCourt(j) + (j == _aujourdhui() ? ' •' : '')),
                          selected: j == _jour,
                          onSelected: (_) => setState(() => _jour = j),
                        ),
                      ),
                  ]),
                ),
              ],
            ]),
          );

          if (!large) {
            return Column(children: [
              entete,
              const Divider(height: 1),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 20), children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(jourLong(_jour!)[0].toUpperCase() + jourLong(_jour!).substring(1),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                  ..._jourParCreneau(_jour!),
                ]),
              ),
            ]);
          }

          // Vue semaine (ordinateur)
          return Column(children: [
            entete,
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final j in jours)
                    Container(
                      width: 230,
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: j == _aujourdhui() ? const Color(0xFFFFF7E8) : Colors.white.withValues(alpha: .6),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: j == _aujourdhui() ? Couleurs.soleil : Couleurs.ligne),
                      ),
                      child: SingleChildScrollView(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Expanded(
                              child: Text(jourCourt(j)[0].toUpperCase() + jourCourt(j).substring(1),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            ),
                            if (d.estAdmin)
                              IconButton(
                                tooltip: 'Ajouter une activité ce jour',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.add_circle_outline, size: 20),
                                onPressed: () => _editer(jour: j),
                              ),
                          ]),
                          ..._jourParCreneau(j, compacte: true),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ]);
        },
      );
}

/// Création / modification d'une activité.
class _DialogueActivite extends StatefulWidget {
  final Donnees donnees;
  final Activite? activite;
  final DateTime jour;
  const _DialogueActivite({required this.donnees, this.activite, required this.jour});
  @override
  State<_DialogueActivite> createState() => _DialogueActiviteState();
}

class _DialogueActiviteState extends State<_DialogueActivite> {
  Donnees get d => widget.donnees;
  Activite? get a => widget.activite;

  late final _titre = TextEditingController(text: a?.titre ?? '');
  late final _lieu = TextEditingController(text: a?.lieu ?? '');
  late final _description = TextEditingController(text: a?.description ?? '');
  late final _materiel = TextEditingController(text: a?.materiel ?? '');
  late DateTime _jour = a?.jour ?? widget.jour;
  late String _creneau = a?.creneau ?? 'matin';
  late String? _debut = a?.heureDebut;
  late String? _fin = a?.heureFin;
  late bool _sortie = a?.sortie ?? false;
  late final Set<String> _groupes = {...?a?.groupes};
  late final Set<String> _animateurs = {...?a?.animateurs};
  bool _envoi = false;
  String? _erreur;

  Future<void> _heure(bool debut) async {
    final actuel = debut ? _debut : _fin;
    final initial = actuel != null && actuel.length >= 5
        ? TimeOfDay(hour: int.parse(actuel.substring(0, 2)), minute: int.parse(actuel.substring(3, 5)))
        : TimeOfDay(hour: debut ? (_creneau == 'apres_midi' ? 14 : 9) : (_creneau == 'matin' ? 12 : 16), minute: 0);
    final t = await showTimePicker(context: context, initialTime: initial);
    if (t == null) return;
    final v = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';
    setState(() {
      if (debut) {
        _debut = v;
      } else {
        _fin = v;
      }
    });
  }

  Future<void> _valider() async {
    if (_titre.text.trim().isEmpty) {
      setState(() => _erreur = 'Donne un titre à l\'activité.');
      return;
    }
    setState(() { _envoi = true; _erreur = null; });
    final nouvelle = a == null;
    final act = Activite(
      id: a?.id ?? '',
      session: a?.session ?? d.sessionChoisie!,
      jour: _jour,
      creneau: _creneau,
      heureDebut: _debut,
      heureFin: _fin,
      titre: _titre.text.trim(),
      lieu: _lieu.text.trim(),
      description: _description.text.trim(),
      materiel: _materiel.text.trim(),
      sortie: _sortie,
      groupes: _groupes.toList(),
      animateurs: _animateurs.toList(),
    );
    try {
      final r = await Api.enregistrerActivite(act, nouvelle: nouvelle);
      d.activites.removeWhere((x) => x.id == r.id);
      d.activites.add(r);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final jours = d.session?.jours ?? [_jour];
    final equipe = d.membres.where((m) => m.actif).toList();
    return AlertDialog(
      title: Text(a == null ? 'Nouvelle activité' : 'Modifier l\'activité'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: _titre, autofocus: a == null, decoration: const InputDecoration(labelText: 'Activité (ex. Tir à l\'arc, Atelier cuisine…)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: jours.any((j) => jourIso(j) == jourIso(_jour)) ? jourIso(_jour) : jourIso(jours.first),
              decoration: const InputDecoration(labelText: 'Jour'),
              items: [for (final j in jours) DropdownMenuItem(value: jourIso(j), child: Text(jourLong(j)))],
              onChanged: (v) => setState(() => _jour = DateTime.parse(v!)),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: [for (final e in creneaux.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {_creneau},
              onSelectionChanged: (v) => setState(() => _creneau = v.first),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _heure(true), child: Text(_debut == null ? 'Début (facultatif)' : 'Début : ${heureCourte(_debut)}'))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: () => _heure(false), child: Text(_fin == null ? 'Fin (facultatif)' : 'Fin : ${heureCourte(_fin)}'))),
              if (_debut != null || _fin != null)
                IconButton(tooltip: 'Effacer les horaires', icon: const Icon(Icons.clear), onPressed: () => setState(() { _debut = null; _fin = null; })),
            ]),
            const SizedBox(height: 10),
            TextField(controller: _lieu, decoration: const InputDecoration(labelText: 'Lieu (facultatif)')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('🚌 C\'est une sortie', style: TextStyle(fontWeight: FontWeight.w800)),
              value: _sortie,
              onChanged: (v) => setState(() => _sortie = v),
            ),
            const Text('Groupes concernés', style: TextStyle(fontWeight: FontWeight.w800)),
            const Text('Aucun coché = tous les enfants', style: TextStyle(fontSize: 12, color: Couleurs.gris)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final g in d.groupesSession)
                FilterChip(
                  avatar: CircleAvatar(backgroundColor: couleurDe(g.couleur), radius: 6),
                  label: Text(g.nom),
                  selected: _groupes.contains(g.id),
                  onSelected: (v) => setState(() => v ? _groupes.add(g.id) : _groupes.remove(g.id)),
                ),
              if (d.groupesSession.isEmpty) const Text('Pas encore de groupes pour cette session.', style: TextStyle(color: Couleurs.gris)),
            ]),
            const SizedBox(height: 12),
            const Text('Animateur(s) responsable(s)', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final m in equipe)
                FilterChip(
                  label: Text(m.nom.isEmpty ? m.email : m.nom),
                  selected: _animateurs.contains(m.userId),
                  onSelected: (v) => setState(() => v ? _animateurs.add(m.userId) : _animateurs.remove(m.userId)),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _materiel, minLines: 1, maxLines: 3, decoration: const InputDecoration(labelText: 'Matériel à prévoir (facultatif)')),
            const SizedBox(height: 10),
            TextField(controller: _description, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Déroulé / consignes (facultatif)')),
            if (_erreur != null) ...[
              const SizedBox(height: 10),
              Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _valider, child: Text(a == null ? 'Ajouter' : 'Enregistrer')),
      ],
    );
  }
}

/// Choix des jours sur lesquels copier une activité.
class _DialogueDuplication extends StatefulWidget {
  final SessionCentre session;
  final DateTime source;
  const _DialogueDuplication({required this.session, required this.source});
  @override
  State<_DialogueDuplication> createState() => _DialogueDuplicationState();
}

class _DialogueDuplicationState extends State<_DialogueDuplication> {
  final Set<DateTime> _jours = {};

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Copier sur d\'autres jours'),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final j in widget.session.jours.where((j) => jourIso(j) != jourIso(widget.source)))
              CheckboxListTile(
                dense: true,
                title: Text(jourLong(j)),
                value: _jours.contains(j),
                onChanged: (v) => setState(() => v == true ? _jours.add(j) : _jours.remove(j)),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(onPressed: _jours.isEmpty ? null : () => Navigator.pop(context, _jours), child: Text('Copier (${_jours.length})')),
        ],
      );
}
