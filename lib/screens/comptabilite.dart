import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../services/exports.dart';
import '../widgets/commun.dart';

final _dateCourte = DateFormat('dd/MM/yyyy', 'fr_FR');
final _mois = DateFormat('MMMM yyyy', 'fr_FR');

/// Comptabilité de l'association : opérations, justificatifs, soldes, bilan.
class EcranComptabilite extends StatefulWidget {
  final Donnees donnees;
  const EcranComptabilite({super.key, required this.donnees});
  @override
  State<EcranComptabilite> createState() => _EcranComptabiliteState();
}

class _EcranComptabiliteState extends State<EcranComptabilite> {
  List<CategorieCompta> _categories = [];
  List<OperationCompta> _operations = [];
  ReglagesCompta? _reglages;
  bool _chargement = true;
  String? _erreur;

  int? _annee; // null = tout
  String _vue = 'operations'; // operations | regulariser | bilan
  String _recherche = '';
  String _filtreType = '';
  int? _filtreCategorie;
  bool _sansJustificatif = false;
  int _page = 0;
  int _parPage = 25;
  String _tri = 'date'; // date | montant
  bool _desc = true;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _chargement = true; _erreur = null; });
    try {
      final r = await Future.wait([Api.categoriesCompta(), Api.operationsCompta(), Api.reglagesCompta()]);
      _categories = r[0] as List<CategorieCompta>;
      _operations = r[1] as List<OperationCompta>;
      _reglages = r[2] as ReglagesCompta;
      final annees = _annees;
      if (_annee == null || !annees.contains(_annee)) {
        _annee = annees.contains(DateTime.now().year) ? DateTime.now().year : (annees.isEmpty ? null : annees.last);
      }
    } catch (e) {
      _erreur = messageErreur(e);
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  List<int> get _annees => (_operations.map((o) => o.date.year).toSet().toList()..sort());

  CategorieCompta? _cat(int? id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<OperationCompta> get _operationsAnnee => _annee == null ? _operations : _operations.where((o) => o.date.year == _annee).toList();

  double _solde(String compte, {DateTime? jusquau}) {
    final r = _reglages;
    var s = compte == 'banque' ? (r?.banque ?? 0) : (r?.caisse ?? 0);
    for (final o in _operations) {
      if (jusquau != null && o.date.isAfter(jusquau)) continue;
      s += o.effetSur(compte);
    }
    return s;
  }

  // ---------------------------------------------------------------- Actions
  Future<void> _editer({OperationCompta? o, String type = 'depense'}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogueOperation(
        operation: o,
        typeInitial: type,
        categories: _categories,
        sessions: widget.donnees.nomsSessions,
      ),
    );
    if (r == true) _charger();
  }

  Future<void> _reglagesOuverture() async {
    final r = _reglages ?? ReglagesCompta(dateOuverture: DateTime(2025, 1, 1), banque: 0, caisse: 0);
    final banque = TextEditingController(text: r.banque.toString());
    final caisse = TextEditingController(text: r.caisse.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Soldes d\'ouverture'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Au ${_dateCourte.format(r.dateOuverture)} (début du suivi)', style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: banque, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Solde de la banque (€)')),
            const SizedBox(height: 10),
            TextField(controller: caisse, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Argent en caisse (€)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true) return;
    r
      ..banque = double.tryParse(banque.text.replaceAll(',', '.').trim()) ?? r.banque
      ..caisse = double.tryParse(caisse.text.replaceAll(',', '.').trim()) ?? r.caisse;
    try {
      await Api.enregistrerReglagesCompta(r);
      setState(() => _reglages = r);
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  /// Journal au format du fichier Excel (2 lignes par opération), pour le comptable.
  void _copierJournal() {
    String n(double v) => v.toStringAsFixed(2).replaceAll('.', ',');
    final lignes = <List<String>>[];
    for (final o in _operationsAnnee) {
      final d = _dateCourte.format(o.date);
      final an = '${o.date.year}';
      String compteT(String t) => t == 'caisse' ? '530' : '512';
      String libT(String t) => t == 'caisse' ? 'Caisse' : 'Banques';
      final commentaire = [moyensCompta[o.moyen] == 'Non précisé' ? '' : moyensCompta[o.moyen] ?? '', o.libelle].where((x) => x.isNotEmpty).join(' – ');
      if (o.type == 'transfert') {
        lignes.add([compteT(o.tresorerie), an, d, libT(o.tresorerie), commentaire, n(o.montant), '']);
        lignes.add([compteT(o.vers ?? 'banque'), an, d, libT(o.vers ?? 'banque'), commentaire, '', n(o.montant)]);
        continue;
      }
      final c = _cat(o.categorieId);
      final sortie = o.type == 'depense';
      lignes.add([compteT(o.tresorerie), an, d, libT(o.tresorerie), '', sortie ? n(o.montant) : '', sortie ? '' : n(o.montant)]);
      lignes.add([c == null ? '' : '${c.compte}', an, d, c?.libelle ?? 'À préciser', commentaire, sortie ? '' : n(o.montant), sortie ? n(o.montant) : '']);
    }
    copierTableau(context, ['N°Compte', 'Année', 'Date', 'Libellé PCG', 'Libellé / commentaire', 'Débit', 'Crédit'], lignes,
        quoi: 'Journal ${_annee ?? ''}'.trim());
  }

  // ---------------------------------------------------------------- Affichage
  Widget _indicateurs() {
    final ops = _operationsAnnee;
    final rec = ops.where((o) => o.type == 'recette').fold(0.0, (t, o) => t + o.montant);
    final dep = ops.where((o) => o.type == 'depense').fold(0.0, (t, o) => t + o.montant);
    final banque = _solde('banque');
    final caisse = _solde('caisse');
    Widget tuile(String titre, String valeur, Color couleur, {String? detail, VoidCallback? onTap}) => Expanded(
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titre, style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 4),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                      child: Text(valeur, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: couleur))),
                  if (detail != null) Text(detail, style: const TextStyle(color: Couleurs.gris, fontSize: 11.5)),
                ]),
              ),
            ),
          ),
        );
    final large = MediaQuery.sizeOf(context).width >= 700;
    final tuiles = [
      tuile('Banque', euros2(banque), Couleurs.encre, detail: 'solde actuel', onTap: _reglagesOuverture),
      tuile('Caisse', euros2(caisse), caisse < 0 ? Couleurs.erreur : Couleurs.encre, detail: caisse < 0 ? 'négatif : recettes en espèces non saisies ?' : 'espèces', onTap: _reglagesOuverture),
      tuile('Recettes ${_annee ?? ''}', euros2(rec), Couleurs.menthe),
      tuile('Dépenses ${_annee ?? ''}', euros2(dep), Couleurs.corail),
      tuile('Résultat ${_annee ?? ''}', euros2(rec - dep), rec - dep >= 0 ? Couleurs.menthe : Couleurs.erreur),
    ];
    if (large) return Row(children: [for (var k = 0; k < tuiles.length; k++) ...[if (k > 0) const SizedBox(width: 10), tuiles[k]]]);
    return Column(children: [
      Row(children: [tuiles[0], const SizedBox(width: 10), tuiles[1]]),
      const SizedBox(height: 10),
      Row(children: [tuiles[2], const SizedBox(width: 10), tuiles[3]]),
      const SizedBox(height: 10),
      Row(children: [tuiles[4]]),
    ]);
  }

  Widget _ligne(OperationCompta o) {
    final c = _cat(o.categorieId);
    final signe = o.type == 'recette' ? '+' : o.type == 'depense' ? '−' : '⇄';
    final couleur = o.type == 'recette' ? Couleurs.menthe : o.type == 'depense' ? Couleurs.corail : Couleurs.gris;
    final titre = o.type == 'transfert'
        ? (o.vers == 'banque' ? 'Dépôt d\'espèces en banque' : 'Retrait d\'espèces')
        : (c?.libelle ?? 'Catégorie à préciser');
    final sous = [
      if (o.libelle.isNotEmpty && o.type != 'transfert') o.libelle,
      if (o.moyen.isNotEmpty) moyensCompta[o.moyen] ?? o.moyen,
      if (o.type != 'transfert' && o.tresorerie == 'caisse') 'Caisse',
      if (o.session != null && o.session!.isNotEmpty) o.session!,
    ].join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _editer(o: o),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            SizedBox(
              width: 50,
              child: Column(children: [
                Text(DateFormat('dd', 'fr_FR').format(o.date), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                Text(DateFormat('MMM', 'fr_FR').format(o.date), style: const TextStyle(color: Couleurs.gris, fontSize: 11, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titre, style: TextStyle(fontWeight: FontWeight.w800, color: c == null && o.type != 'transfert' ? Couleurs.erreur : Couleurs.encre)),
                if (sous.isNotEmpty) Text(sous, style: const TextStyle(color: Couleurs.gris, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (o.aRegulariser)
                  Text('⚠️ ${o.motif.isEmpty ? 'À régulariser' : o.motif}',
                      style: const TextStyle(color: Color(0xFFB5462C), fontSize: 12, fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            if (o.justificatifs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.attach_file, size: 16, color: Couleurs.gris),
                  Text('${o.justificatifs.length}', style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
                ]),
              ),
            Text('$signe ${euros2(o.montant)}', style: TextStyle(fontWeight: FontWeight.w900, color: couleur, fontSize: 15)),
          ]),
        ),
      ),
    );
  }

  Widget _listeOperations({required bool regulariser}) {
    final q = _recherche.toLowerCase().trim();
    final liste = (regulariser ? _operations.where((o) => o.aRegulariser) : _operationsAnnee).where((o) {
      if (_filtreType.isNotEmpty && o.type != _filtreType) return false;
      if (_filtreCategorie != null && o.categorieId != _filtreCategorie) return false;
      if (_sansJustificatif && (o.justificatifs.isNotEmpty || o.type == 'transfert')) return false;
      if (q.isEmpty) return true;
      final c = _cat(o.categorieId);
      return o.libelle.toLowerCase().contains(q) || (c?.libelle.toLowerCase().contains(q) ?? false) || o.montant.toStringAsFixed(2).contains(q.replaceAll(',', '.'));
    }).toList()
      ..sort((a, b) {
        final r = _tri == 'montant' ? a.montant.compareTo(b.montant) : a.date.compareTo(b.date);
        return _desc ? -r : r;
      });
    final nbPages = liste.isEmpty ? 1 : ((liste.length - 1) ~/ _parPage) + 1;
    final page = _page.clamp(0, nbPages - 1);
    final visibles = liste.skip(page * _parPage).take(_parPage).toList();
    final large = MediaQuery.sizeOf(context).width >= 900;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (regulariser)
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(12)),
          child: Text(
            liste.isEmpty
                ? 'Rien à régulariser 👍'
                : '${liste.length} opération(s) à reprendre : catégorie manquante, justificatif absent ou note à vérifier. Ouvre une opération, corrige-la (ajoute la facture, choisis la catégorie…) puis décoche « À régulariser ».',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 280,
          child: TextField(
            decoration: const InputDecoration(hintText: 'Rechercher (libellé, montant…)', prefixIcon: Icon(Icons.search), isDense: true),
            onChanged: (v) => setState(() { _recherche = v; _page = 0; }),
          ),
        ),
        for (final e in {'': 'Tout', 'depense': 'Dépenses', 'recette': 'Recettes', 'transfert': 'Banque ⇄ caisse'}.entries)
          ChoiceChip(label: Text(e.value), selected: _filtreType == e.key, onSelected: (_) => setState(() { _filtreType = e.key; _page = 0; })),
        FilterChip(label: const Text('Sans justificatif'), selected: _sansJustificatif, onSelected: (v) => setState(() { _sansJustificatif = v; _page = 0; })),
        SizedBox(
          width: 260,
          child: DropdownButtonFormField<int?>(
            initialValue: _filtreCategorie,
            isExpanded: true,
            decoration: const InputDecoration(isDense: true, hintText: 'Toutes les catégories'),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Toutes les catégories')),
              for (final c in _categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.libelle, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() { _filtreCategorie = v; _page = 0; }),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      if (liste.isEmpty && !regulariser)
        const MessageCentre(icone: Icons.receipt_long_outlined, texte: 'Aucune opération.')
      else if (liste.isNotEmpty) ...[
        _resumeFiltre(liste),
        const SizedBox(height: 8),
        if (large) _tableau(visibles) else ...[for (final o in visibles) Padding(padding: const EdgeInsets.only(bottom: 6), child: _ligne(o))],
        const SizedBox(height: 10),
        _pagination(liste.length, page, nbPages),
      ],
    ]);
  }

  Widget _resumeFiltre(List<OperationCompta> liste) {
    final rec = liste.where((o) => o.type == 'recette').fold(0.0, (t, o) => t + o.montant);
    final dep = liste.where((o) => o.type == 'depense').fold(0.0, (t, o) => t + o.montant);
    return Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('${liste.length} opération${liste.length > 1 ? 's' : ''}', style: const TextStyle(fontWeight: FontWeight.w900)),
      Text('Recettes ${euros2(rec)}', style: const TextStyle(color: Color(0xFF18715F), fontWeight: FontWeight.w700)),
      Text('Dépenses ${euros2(dep)}', style: const TextStyle(color: Color(0xFFB5462C), fontWeight: FontWeight.w700)),
      if (MediaQuery.sizeOf(context).width < 900)
        DropdownButton<String>(
          value: '$_tri-$_desc',
          underline: const SizedBox(),
          items: const [
            DropdownMenuItem(value: 'date-true', child: Text('Plus récentes d\'abord')),
            DropdownMenuItem(value: 'date-false', child: Text('Plus anciennes d\'abord')),
            DropdownMenuItem(value: 'montant-true', child: Text('Montant décroissant')),
            DropdownMenuItem(value: 'montant-false', child: Text('Montant croissant')),
          ],
          onChanged: (v) {
            if (v == null) return;
            final p = v.split('-');
            setState(() { _tri = p[0]; _desc = p[1] == 'true'; _page = 0; });
          },
        ),
    ]);
  }

  Widget _entete(String texte, {int flex = 1, String? tri, bool droite = false}) {
    final actif = tri != null && _tri == tri;
    final contenu = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(texte, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: actif ? Couleurs.encre : Couleurs.gris)),
      if (actif) Icon(_desc ? Icons.arrow_downward : Icons.arrow_upward, size: 14),
    ]);
    return Expanded(
      flex: flex,
      child: Align(
        alignment: droite ? Alignment.centerRight : Alignment.centerLeft,
        child: tri == null
            ? contenu
            : InkWell(
                onTap: () => setState(() {
                  if (_tri == tri) {
                    _desc = !_desc;
                  } else {
                    _tri = tri;
                    _desc = true;
                  }
                  _page = 0;
                }),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: contenu),
              ),
      ),
    );
  }

  Widget _tableau(List<OperationCompta> ops) {
    const gris = TextStyle(color: Couleurs.gris, fontSize: 13);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Container(
          color: Couleurs.ligne.withValues(alpha: 0.5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            _entete('Date', flex: 3, tri: 'date'),
            _entete('Catégorie', flex: 6),
            _entete('Libellé', flex: 7),
            _entete('Paiement', flex: 3),
            _entete('Compte', flex: 2),
            const SizedBox(width: 30),
            _entete('Montant', flex: 3, tri: 'montant', droite: true),
          ]),
        ),
        for (var k = 0; k < ops.length; k++) _ligneTableau(ops[k], k.isOdd, gris),
      ]),
    );
  }

  Widget _ligneTableau(OperationCompta o, bool impair, TextStyle gris) {
    final c = _cat(o.categorieId);
    final couleur = o.type == 'recette' ? const Color(0xFF18715F) : o.type == 'depense' ? const Color(0xFFB5462C) : Couleurs.gris;
    final signe = o.type == 'recette' ? '+' : o.type == 'depense' ? '−' : '⇄';
    final categorie = o.type == 'transfert'
        ? (o.vers == 'banque' ? 'Dépôt d\'espèces' : 'Retrait d\'espèces')
        : (c?.libelle ?? 'À préciser');
    return Material(
      color: impair ? Couleurs.ligne.withValues(alpha: 0.18) : Colors.transparent,
      child: InkWell(
        onTap: () => _editer(o: o),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(children: [
            Expanded(flex: 3, child: Text(_dateCourte.format(o.date), style: const TextStyle(fontWeight: FontWeight.w700))),
            Expanded(
              flex: 6,
              child: Row(children: [
                if (o.aRegulariser)
                  Tooltip(message: o.motif.isEmpty ? 'À régulariser' : o.motif, child: const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFD08A1E)))),
                Expanded(
                  child: Text(categorie,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: c == null && o.type != 'transfert' ? Couleurs.erreur : Couleurs.encre)),
                ),
              ]),
            ),
            Expanded(flex: 7, child: Text(o.libelle, maxLines: 1, overflow: TextOverflow.ellipsis, style: gris)),
            Expanded(flex: 3, child: Text(o.moyen.isEmpty ? '' : (moyensCompta[o.moyen] ?? o.moyen), maxLines: 1, overflow: TextOverflow.ellipsis, style: gris)),
            Expanded(flex: 2, child: Text(o.type == 'transfert' ? '' : (o.tresorerie == 'caisse' ? 'Caisse' : 'Banque'), style: gris)),
            SizedBox(
              width: 30,
              child: o.justificatifs.isEmpty ? null : Tooltip(message: '${o.justificatifs.length} justificatif(s)', child: const Icon(Icons.attach_file, size: 16, color: Couleurs.gris)),
            ),
            Expanded(
              flex: 3,
              child: Text('$signe ${euros2(o.montant)}', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w900, color: couleur)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _pagination(int total, int page, int nbPages) {
    final debut = page * _parPage + 1;
    final fin = (debut + _parPage - 1).clamp(1, total);
    // Numéros affichés : première, dernière, et 2 autour de la page courante
    final numeros = <int>{0, nbPages - 1};
    for (var k = page - 2; k <= page + 2; k++) {
      if (k >= 0 && k < nbPages) numeros.add(k);
    }
    final tries = numeros.toList()..sort();
    final boutons = <Widget>[];
    int? precedent;
    for (final n in tries) {
      if (precedent != null && n - precedent > 1) boutons.add(const Padding(padding: EdgeInsets.symmetric(horizontal: 2), child: Text('…')));
      boutons.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: n == page
            ? FilledButton(onPressed: null, style: FilledButton.styleFrom(minimumSize: const Size(40, 38), padding: EdgeInsets.zero, disabledBackgroundColor: Couleurs.encre, disabledForegroundColor: Colors.white), child: Text('${n + 1}'))
            : OutlinedButton(onPressed: () => setState(() => _page = n), style: OutlinedButton.styleFrom(minimumSize: const Size(40, 38), padding: EdgeInsets.zero), child: Text('${n + 1}')),
      ));
      precedent = n;
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text('$debut–$fin sur $total', style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
        Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Page précédente', onPressed: page > 0 ? () => setState(() => _page = page - 1) : null, icon: const Icon(Icons.chevron_left)),
          ...boutons,
          IconButton(tooltip: 'Page suivante', onPressed: page < nbPages - 1 ? () => setState(() => _page = page + 1) : null, icon: const Icon(Icons.chevron_right)),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('Par page ', style: TextStyle(color: Couleurs.gris)),
          DropdownButton<int>(
            value: _parPage,
            underline: const SizedBox(),
            items: const [DropdownMenuItem(value: 25, child: Text('25')), DropdownMenuItem(value: 50, child: Text('50')), DropdownMenuItem(value: 100, child: Text('100'))],
            onChanged: (v) => setState(() { _parPage = v ?? 25; _page = 0; }),
          ),
        ]),
      ],
    );
  }

  Widget _bilan() {
    final ops = _operationsAnnee;
    Map<int?, double> totaux(String type) {
      final m = <int?, double>{};
      for (final o in ops.where((o) => o.type == type)) {
        m[o.categorieId] = (m[o.categorieId] ?? 0) + o.montant;
      }
      return m;
    }

    Widget bloc(String titre, String type, Color couleur) {
      final t = totaux(type);
      final total = t.values.fold(0.0, (a, b) => a + b);
      final lignes = t.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(titre, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
              Text(euros2(total), style: TextStyle(fontWeight: FontWeight.w900, color: couleur, fontSize: 17)),
            ]),
            const SizedBox(height: 10),
            for (final e in lignes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(_cat(e.key)?.libelle ?? 'À préciser', style: TextStyle(fontWeight: FontWeight.w700, color: e.key == null ? Couleurs.erreur : Couleurs.encre))),
                    Text(euros2(e.value), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: total == 0 ? 0 : e.value / total, minHeight: 6, color: couleur, backgroundColor: Couleurs.ligne),
                  ),
                ]),
              ),
          ]),
        ),
      );
    }

    // Tableau par mois
    final parMois = <String, List<double>>{};
    for (final o in ops) {
      if (o.type == 'transfert') continue;
      final k = DateFormat('yyyy-MM').format(o.date);
      parMois.putIfAbsent(k, () => [0, 0]);
      parMois[k]![o.type == 'recette' ? 0 : 1] += o.montant;
    }
    final mois = parMois.keys.toList()..sort();
    final large = MediaQuery.sizeOf(context).width >= 1000;
    final blocs = [bloc('Recettes', 'recette', Couleurs.menthe), bloc('Dépenses', 'depense', Couleurs.corail)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (large)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: blocs[0]), const SizedBox(width: 12), Expanded(child: blocs[1])])
      else ...[blocs[0], const SizedBox(height: 12), blocs[1]],
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Mois par mois', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 32,
                dataRowMaxHeight: 38,
                columns: const [
                  DataColumn(label: Text('Mois')),
                  DataColumn(label: Text('Recettes'), numeric: true),
                  DataColumn(label: Text('Dépenses'), numeric: true),
                  DataColumn(label: Text('Résultat'), numeric: true),
                ],
                rows: [
                  for (final m in mois)
                    DataRow(cells: [
                      DataCell(Text(_mois.format(DateTime.parse('$m-01')))),
                      DataCell(Text(euros2(parMois[m]![0]), style: const TextStyle(color: Color(0xFF18715F)))),
                      DataCell(Text(euros2(parMois[m]![1]), style: const TextStyle(color: Color(0xFFB5462C)))),
                      DataCell(Text(euros2(parMois[m]![0] - parMois[m]![1]), style: const TextStyle(fontWeight: FontWeight.w800))),
                    ]),
                ],
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement && _operations.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_erreur != null && _operations.isEmpty) {
      return MessageCentre(icone: Icons.cloud_off, texte: _erreur!, action: FilledButton(onPressed: _charger, child: const Text('Réessayer')));
    }
    final aReg = _operations.where((o) => o.aRegulariser).length;
    return RefreshIndicator(
      onRefresh: _charger,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.icon(onPressed: () => _editer(type: 'depense'), icon: const Icon(Icons.remove), label: const Text('Dépense')),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Couleurs.menthe),
              onPressed: () => _editer(type: 'recette'),
              icon: const Icon(Icons.add),
              label: const Text('Recette'),
            ),
            OutlinedButton.icon(onPressed: () => _editer(type: 'transfert'), icon: const Icon(Icons.swap_horiz), label: const Text('Banque ⇄ caisse')),
            OutlinedButton.icon(onPressed: _copierJournal, icon: const Icon(Icons.table_view), label: const Text('Copier pour le comptable')),
            IconButton(tooltip: 'Actualiser', onPressed: _charger, icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final a in _annees) ChoiceChip(label: Text('$a'), selected: _annee == a, onSelected: (_) => setState(() { _annee = a; _page = 0; })),
            ChoiceChip(label: const Text('Tout'), selected: _annee == null, onSelected: (_) => setState(() { _annee = null; _page = 0; })),
          ]),
          const SizedBox(height: 12),
          _indicateurs(),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: [
              const ButtonSegment(value: 'operations', icon: Icon(Icons.list_alt), label: Text('Opérations')),
              ButtonSegment(value: 'regulariser', icon: const Icon(Icons.warning_amber), label: Text('À régulariser ($aReg)')),
              const ButtonSegment(value: 'bilan', icon: Icon(Icons.pie_chart_outline), label: Text('Bilan')),
            ],
            selected: {_vue},
            onSelectionChanged: (v) => setState(() { _vue = v.first; _page = 0; }),
          ),
          const SizedBox(height: 12),
          if (_vue == 'bilan') _bilan() else _listeOperations(regulariser: _vue == 'regulariser'),
        ],
      ),
    );
  }
}

String euros2(double v) => NumberFormat.currency(locale: 'fr_FR', symbol: '€', decimalDigits: 2).format(v);

// ---------------------------------------------------------------- Saisie d'une opération
class _FichierEnAttente {
  final String nom;
  final Uint8List octets;
  _FichierEnAttente(this.nom, this.octets);
}

class _DialogueOperation extends StatefulWidget {
  final OperationCompta? operation;
  final String typeInitial;
  final List<CategorieCompta> categories;
  final List<String> sessions;
  const _DialogueOperation({this.operation, required this.typeInitial, required this.categories, required this.sessions});
  @override
  State<_DialogueOperation> createState() => _DialogueOperationState();
}

class _DialogueOperationState extends State<_DialogueOperation> {
  OperationCompta? get o => widget.operation;
  late String _type = o?.type ?? widget.typeInitial;
  late DateTime _date = o?.date ?? DateTime.now();
  late final _montant = TextEditingController(text: o == null ? '' : o!.montant.toStringAsFixed(2).replaceAll('.', ','));
  late final _libelle = TextEditingController(text: o?.libelle ?? '');
  late final _motif = TextEditingController(text: o?.motif ?? '');
  late int? _categorie = o?.categorieId;
  late String _moyen = o?.moyen ?? (widget.typeInitial == 'transfert' ? 'especes' : 'cb');
  late String _tresorerie = o?.tresorerie ?? 'banque';
  late String? _session = o?.session;
  late bool _aRegulariser = o?.aRegulariser ?? false;
  late final List<Justificatif> _justificatifs = [...?o?.justificatifs];
  final List<_FichierEnAttente> _enAttente = [];
  final List<String> _aSupprimer = [];
  bool _envoi = false;
  String? _erreur;

  bool get _camera => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _ajouterFichier() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'],
      allowMultiple: true,
      withData: true,
    );
    if (r == null) return;
    setState(() {
      for (final f in r.files) {
        if (f.bytes != null) _enAttente.add(_FichierEnAttente(f.name, f.bytes!));
      }
    });
  }

  Future<void> _photo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 80, maxWidth: 2200);
    if (x == null) return;
    final octets = await x.readAsBytes();
    setState(() => _enAttente.add(_FichierEnAttente('facture-${DateFormat('yyyyMMdd-HHmmss').format(DateTime.now())}.jpg', octets)));
  }

  Future<void> _voir(Justificatif j) async {
    try {
      final u = await Api.lienJustificatif(j.chemin);
      await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  Future<void> _valider() async {
    final m = double.tryParse(_montant.text.replaceAll('€', '').replaceAll(' ', '').replaceAll(',', '.').trim());
    if (m == null || m <= 0) return setState(() => _erreur = 'Indique un montant valide.');
    if (_type != 'transfert' && _categorie == null && !_aRegulariser) {
      return setState(() => _erreur = 'Choisis une catégorie (ou coche « À régulariser »).');
    }
    setState(() { _envoi = true; _erreur = null; });
    try {
      final op = OperationCompta(
        id: o?.id ?? '',
        date: _date,
        type: _type,
        categorieId: _type == 'transfert' ? null : _categorie,
        tresorerie: _tresorerie,
        vers: _type == 'transfert' ? (_tresorerie == 'banque' ? 'caisse' : 'banque') : null,
        moyen: _moyen,
        libelle: _libelle.text.trim(),
        montant: m,
        session: _session,
        justificatifs: _justificatifs,
        aRegulariser: _aRegulariser,
        motif: _aRegulariser ? _motif.text.trim() : '',
      );
      // 1. Enregistrer (pour avoir un identifiant), 2. envoyer les fichiers, 3. mettre à jour la liste
      var enregistree = await Api.enregistrerOperation(op);
      if (_enAttente.isNotEmpty) {
        for (final f in _enAttente) {
          enregistree.justificatifs.add(await Api.envoyerJustificatif(enregistree.id, f.octets, f.nom));
        }
        enregistree = await Api.enregistrerOperation(enregistree);
      }
      for (final c in _aSupprimer) {
        try {
          await Api.supprimerJustificatif(c);
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _supprimer() async {
    if (!await confirmer(context, 'Supprimer l\'opération', 'Supprimer définitivement cette opération et ses justificatifs ?', bouton: 'Supprimer', danger: true)) return;
    try {
      await Api.supprimerOperation(o!);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _erreur = messageErreur(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.categories.where((c) => c.type == _type).toList();
    if (_categorie != null && !cats.any((c) => c.id == _categorie)) {
      // catégorie d'un autre type (ex. après changement de type) : on la garde visible
      final c = widget.categories.where((x) => x.id == _categorie);
      cats.insertAll(0, c);
    }
    final titre = o == null
        ? (_type == 'depense' ? 'Nouvelle dépense' : _type == 'recette' ? 'Nouvelle recette' : 'Mouvement banque ⇄ caisse')
        : 'Modifier l\'opération';
    return AlertDialog(
      title: Text(titre),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'depense', label: Text('Dépense')),
                ButtonSegment(value: 'recette', label: Text('Recette')),
                ButtonSegment(value: 'transfert', label: Text('Banque ⇄ caisse')),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _montant,
                  autofocus: o == null,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Montant (€)'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(_dateCourte.format(_date)),
                  onPressed: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2035));
                    if (d != null) setState(() => _date = d);
                  },
                ),
              ),
            ]),
            const SizedBox(height: 12),
            if (_type == 'transfert')
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'caisse', label: Text('Dépôt : caisse → banque')),
                  ButtonSegment(value: 'banque', label: Text('Retrait : banque → caisse')),
                ],
                selected: {_tresorerie},
                onSelectionChanged: (v) => setState(() => _tresorerie = v.first),
              )
            else ...[
              DropdownButtonFormField<int?>(
                initialValue: _categorie,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: [for (final c in cats) DropdownMenuItem<int?>(value: c.id, child: Text('${c.libelle}  (${c.compte})', overflow: TextOverflow.ellipsis))],
                onChanged: (v) => setState(() => _categorie = v),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: moyensCompta.containsKey(_moyen) ? _moyen : '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Paiement'),
                    items: [for (final e in moyensCompta.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() {
                      _moyen = v ?? '';
                      if (_moyen == 'especes') _tresorerie = 'caisse';
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _tresorerie,
                    decoration: const InputDecoration(labelText: 'Compte'),
                    items: const [DropdownMenuItem(value: 'banque', child: Text('Banque')), DropdownMenuItem(value: 'caisse', child: Text('Caisse'))],
                    onChanged: (v) => setState(() => _tresorerie = v ?? 'banque'),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: 12),
            TextField(controller: _libelle, decoration: const InputDecoration(labelText: 'Libellé (fournisseur, n° de chèque, détail…)')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: widget.sessions.contains(_session) ? _session : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Session concernée (facultatif)'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Aucune')),
                for (final s in widget.sessions) DropdownMenuItem<String?>(value: s, child: Text(s)),
              ],
              onChanged: (v) => setState(() => _session = v),
            ),
            const SizedBox(height: 16),
            const Text('Justificatifs (facture, ticket…)', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final j in _justificatifs)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(j.nom.toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.image_outlined),
                title: Text(j.nom, overflow: TextOverflow.ellipsis),
                onTap: () => _voir(j),
                trailing: IconButton(
                  tooltip: 'Retirer',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    _justificatifs.remove(j);
                    _aSupprimer.add(j.chemin);
                  }),
                ),
              ),
            for (final f in _enAttente)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.upload_file, color: Couleurs.menthe),
                title: Text(f.nom, overflow: TextOverflow.ellipsis),
                subtitle: const Text('sera envoyé à l\'enregistrement'),
                trailing: IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(() => _enAttente.remove(f))),
              ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (_camera) OutlinedButton.icon(onPressed: _photo, icon: const Icon(Icons.photo_camera_outlined), label: const Text('Prendre en photo')),
              OutlinedButton.icon(onPressed: _ajouterFichier, icon: const Icon(Icons.attach_file), label: Text(kIsWeb ? 'Photo ou fichier' : 'Ajouter un fichier')),
            ]),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('À régulariser', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('Il manque quelque chose (facture, catégorie…)'),
              value: _aRegulariser,
              onChanged: (v) => setState(() => _aRegulariser = v),
            ),
            if (_aRegulariser) TextField(controller: _motif, decoration: const InputDecoration(labelText: 'Ce qu\'il manque', isDense: true)),
            if (_erreur != null) ...[
              const SizedBox(height: 10),
              Text(_erreur!, style: const TextStyle(color: Couleurs.erreur, fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ),
      actions: [
        if (o != null) TextButton(onPressed: _supprimer, style: TextButton.styleFrom(foregroundColor: Couleurs.erreur), child: const Text('Supprimer')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        FilledButton(onPressed: _envoi ? null : _valider, child: Text(_envoi ? 'Envoi…' : 'Enregistrer')),
      ],
    );
  }
}
