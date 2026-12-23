import 'package:flutter/material.dart';

import '../models.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';
import '../services/exports.dart';
import 'fiche.dart';

class EcranInscriptions extends StatefulWidget {
  final Donnees donnees;
  const EcranInscriptions({super.key, required this.donnees});
  @override
  State<EcranInscriptions> createState() => _EcranInscriptionsState();
}

class _EcranInscriptionsState extends State<EcranInscriptions> {
  String _recherche = '';
  String _filtre = ''; // '', en_attente, valide, refuse, non_paye, sante
  String? _choisiId;

  Donnees get d => widget.donnees;

  List<Inscription> get _liste {
    final q = _recherche.toLowerCase().trim();
    return d.inscriptionsSession.where((i) {
      if (_filtre == 'non_paye' && i.paye) return false;
      if (_filtre == 'sante' && !i.alerteSante) return false;
      if (['en_attente', 'valide', 'refuse'].contains(_filtre) && i.statut != _filtre) return false;
      if (q.isEmpty) return true;
      return i.enfantNom.toLowerCase().contains(q) || i.data.values.any((v) => texte(v).toLowerCase().contains(q));
    }).toList();
  }

  void _ouvrir(Inscription i, bool large) {
    if (large) {
      setState(() => _choisiId = i.id);
    } else {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(i.enfantNom)),
          body: FicheInscription(inscription: i, donnees: d, onSupprimee: () => Navigator.of(context).pop()),
        ),
      ));
    }
  }

  Widget _stats() {
    final l = d.inscriptionsSession;
    Widget stat(String n, String t, Color c) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: c)),
                Text(t, style: const TextStyle(fontSize: 12, color: Couleurs.gris, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        );
    return Row(children: [
      stat('${l.length}', 'Inscrits', Couleurs.encre),
      const SizedBox(width: 8),
      stat('${l.where((i) => i.statut == 'valide').length}', 'Validés', Couleurs.menthe),
      const SizedBox(width: 8),
      if (d.estAdmin) ...[
        stat('${l.where((i) => i.paye).length}', 'Payés', Couleurs.encre),
        const SizedBox(width: 8),
      ],
      stat('${l.where((i) => i.alerteSante).length}', 'Santé ⚠️', Couleurs.corail),
    ]);
  }

  void _copier(List<Inscription> liste) {
    final champs = d.etapes.expand((e) => e.champs).where((c) => !['file', 'signature', 'info', 'consent'].contains(c.type)).toList();
    copierTableau(
      context,
      ['Session', 'Inscrit le', 'Statut', 'Groupe', 'Montant dû', 'Reste à payer', 'E-mail', for (final c in champs) c.label],
      [
        for (final i in liste)
          [
            i.session,
            dateHeure(i.creeLe),
            statutsInscription[i.statut] ?? i.statut,
            d.groupeDe(i)?.nom ?? '',
            euros(d.du(i)),
            euros(d.reste(i)),
            i.email,
            for (final c in champs) texte(i.data[c.id]) + (texte(i.data['${c.id}_autre']).isEmpty ? '' : ' (${texte(i.data['${c.id}_autre'])})'),
          ],
      ],
      quoi: 'Tableau des inscriptions',
    );
  }

  Widget _filtres() {
    final options = <String, String>{
      '': 'Tous',
      'valide': 'Validés',
      'en_attente': 'En attente',
      if (d.estAdmin) 'non_paye': 'Non payés',
      'sante': 'Santé ⚠️',
      'refuse': 'Refusés',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final e in options.entries)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(e.value),
              selected: _filtre == e.key,
              onSelected: (_) => setState(() => _filtre = e.key),
            ),
          ),
      ]),
    );
  }

  Widget _ligne(Inscription i, bool large) {
    final actif = large && _choisiId == i.id;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: actif ? Couleurs.soleil : Couleurs.ligne, width: actif ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _ouvrir(i, large),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: i.alerteSante ? const Color(0xFFFDE4E4) : const Color(0xFFFFF1D6),
              child: Text(i.enfantNom.isEmpty ? '?' : i.enfantNom[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Couleurs.encre)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.enfantNom, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text([i.ageTexte, if (d.sessionChoisie == null) i.session].where((s) => s.isNotEmpty).join(' · '),
                    style: const TextStyle(color: Couleurs.gris, fontSize: 13)),
              ]),
            ),
            Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.end, children: [
              Pastille.statut(i.statut),
              if (d.estAdmin && i.paye) const Pastille('💳 Payé'),
              if (i.alerteSante) const Pastille('⚠️ Santé', fond: Color(0xFFFDE4E4), couleur: Color(0xFFAA3333)),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: d,
        builder: (context, _) {
          final large = MediaQuery.sizeOf(context).width >= 1000;
          final liste = _liste;
          Inscription? choisi;
          for (final i in d.inscriptions) {
            if (i.id == _choisiId) choisi = i;
          }

          final colonne = RefreshIndicator(
            onRefresh: d.charger,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                _stats(),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(hintText: 'Rechercher (nom, téléphone…)', prefixIcon: Icon(Icons.search), isDense: true),
                      onChanged: (v) => setState(() => _recherche = v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.outlined(tooltip: 'Copier le tableau (pour Excel / Google Sheets)', icon: const Icon(Icons.table_view), onPressed: () => _copier(liste)),
                ]),
                const SizedBox(height: 10),
                _filtres(),
                const SizedBox(height: 10),
                if (liste.isEmpty)
                  const MessageCentre(icone: Icons.inbox_outlined, texte: 'Aucune inscription.')
                else
                  for (final i in liste) Padding(padding: const EdgeInsets.only(bottom: 8), child: _ligne(i, large)),
              ],
            ),
          );

          if (!large) return colonne;
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 420, child: colonne),
            const VerticalDivider(width: 1),
            Expanded(
              child: choisi == null
                  ? const MessageCentre(icone: Icons.touch_app_outlined, texte: 'Sélectionne une inscription.')
                  : FicheInscription(
                      key: ValueKey(choisi.id),
                      inscription: choisi,
                      donnees: d,
                      onSupprimee: () => setState(() => _choisiId = null),
                    ),
            ),
          ]);
        },
      );
}
