import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../widgets/commun.dart';

/// Fiche complète d'un enfant inscrit.
class FicheInscription extends StatefulWidget {
  final Inscription inscription;
  final Donnees donnees;
  final VoidCallback? onSupprimee;
  const FicheInscription({super.key, required this.inscription, required this.donnees, this.onSupprimee});
  @override
  State<FicheInscription> createState() => _FicheInscriptionState();
}

class _FicheInscriptionState extends State<FicheInscription> {
  Inscription get i => widget.inscription;
  Donnees get d => widget.donnees;

  late String _statut = i.statut;
  late bool _paye = i.paye;
  late final _note = TextEditingController(text: i.note);
  bool _envoi = false;
  String? _urlSignature;

  static const _clesTechniques = {'declaration_texte', 'envoye_le', 'declaration'};

  @override
  void initState() {
    super.initState();
    _chargerSignature();
  }

  String? get _cleSignature {
    for (final k in i.fichiers.keys) {
      if (k == 'signature' || _typeChamp(k) == 'signature') return k;
    }
    return null;
  }

  String? _typeChamp(String id) {
    for (final e in d.etapes) {
      for (final c in e.champs) {
        if (c.id == id) return c.type;
      }
    }
    return null;
  }

  String _libelle(String id) {
    for (final e in d.etapes) {
      for (final c in e.champs) {
        if (c.id == id) return c.label;
      }
    }
    return id.replaceAll(RegExp(r'_[a-z0-9]{4}$'), '').replaceAll('_', ' ');
  }

  Future<void> _chargerSignature() async {
    final k = _cleSignature;
    if (k == null) return;
    try {
      final u = await Api.lienDocument(i.fichiers[k]!);
      if (mounted) setState(() => _urlSignature = u);
    } catch (_) {}
  }

  Future<void> _ouvrirDocument(String chemin) async {
    try {
      final u = await Api.lienDocument(chemin);
      await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
    } catch (e) {
      afficherErreur(context, e);
    }
  }

  Future<void> _appeler(String numero) async {
    final n = numero.replaceAll(RegExp(r'[^0-9+]'), '');
    if (n.isEmpty) return;
    await launchUrl(Uri.parse('tel:$n'));
  }

  Future<void> _enregistrer() async {
    setState(() => _envoi = true);
    final aStatut = i.statut, aPaye = i.paye, aNote = i.note;
    i.statut = _statut;
    i.paye = _paye;
    i.note = _note.text;
    try {
      await Api.modifierInscription(i);
      d.inscriptionModifiee();
      afficherMessage(context, 'Fiche enregistrée.');
    } catch (e) {
      i..statut = aStatut..paye = aPaye..note = aNote;
      afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  Future<void> _supprimer() async {
    final ok = await confirmer(context, 'Supprimer l\'inscription',
        'Supprimer définitivement l\'inscription de ${i.enfantNom}, ses documents et ses présences ?',
        bouton: 'Supprimer', danger: true);
    if (!ok) return;
    try {
      await Api.supprimerInscription(i);
      d.inscriptionSupprimee(i);
      widget.onSupprimee?.call();
    } catch (e) {
      afficherErreur(context, e);
    }
  }

  Widget _gestion() => Card(
        color: const Color(0xFFFFFBF3),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String>(
                  initialValue: _statut,
                  decoration: const InputDecoration(labelText: 'Statut', isDense: true),
                  items: statutsInscription.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) => setState(() => _statut = v ?? _statut),
                ),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(value: _paye, activeThumbColor: Couleurs.menthe, onChanged: (v) => setState(() => _paye = v)),
                const Text('Paiement reçu', style: TextStyle(fontWeight: FontWeight.w800)),
              ]),
            ]),
            const SizedBox(height: 10),
            TextField(controller: _note, minLines: 1, maxLines: 4, decoration: const InputDecoration(labelText: 'Note interne', isDense: true)),
            const SizedBox(height: 10),
            Row(children: [
              FilledButton.icon(
                onPressed: _envoi ? null : _enregistrer,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Enregistrer'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _supprimer,
                style: TextButton.styleFrom(foregroundColor: Couleurs.erreur),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Supprimer'),
              ),
            ]),
          ]),
        ),
      );

  Widget _alerteSante() {
    final lignes = <String>[];
    if (i.data['allergies'] == 'Oui') lignes.add('Allergies : ${texte(i.data['allergies_details']).isEmpty ? 'oui (non précisé)' : texte(i.data['allergies_details'])}');
    if (i.data['traitement'] == 'Oui') lignes.add('Traitement : ${texte(i.data['traitement_details'])}');
    if (i.data['antecedents'] == 'Oui') lignes.add('Antécédents : ${texte(i.data['antecedents_details'])}');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFDE4E4), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('⚠️ À surveiller', style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFAA3333))),
        for (final l in lignes) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );
  }

  Widget _contacts() {
    final contacts = <(String, String)>[
      (texte(i.data['mere_nom']), texte(i.data['mere_tel'])),
      (texte(i.data['pere_nom']), texte(i.data['pere_tel'])),
      ('Urgence : ${texte(i.data['urgence_nom'])}', texte(i.data['urgence_tel'])),
    ].where((c) => c.$2.trim().isNotEmpty).toList();
    if (contacts.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final c in contacts)
        ActionChip(
          avatar: const Icon(Icons.phone, size: 16),
          label: Text('${c.$1} · ${c.$2}'),
          onPressed: () => _appeler(c.$2),
        ),
    ]);
  }

  List<Widget> _sections() {
    final w = <Widget>[];
    final vus = <String>{};
    for (final e in d.etapes) {
      final lignes = <Widget>[];
      for (final c in e.champs) {
        vus..add(c.id)..add('${c.id}_autre');
        if (['file', 'signature', 'consent', 'info'].contains(c.type)) continue;
        final v = i.data[c.id];
        if (v == null || texte(v).trim().isEmpty) continue;
        final autre = texte(i.data['${c.id}_autre']);
        lignes.add(LigneInfo(c.label, texte(v) + (autre.isNotEmpty ? ' ($autre)' : '')));
      }
      if (lignes.isNotEmpty) w..add(TitreSection(e.titre))..addAll(lignes);
    }
    final autres = i.data.entries
        .where((e) => !vus.contains(e.key) && !_clesTechniques.contains(e.key) && texte(e.value).trim().isNotEmpty)
        .toList();
    if (autres.isNotEmpty) {
      w.add(const TitreSection('Autres réponses'));
      for (final e in autres) {
        w.add(LigneInfo(_libelle(e.key), texte(e.value)));
      }
    }
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final docs = i.fichiers.entries.where((e) => e.key != _cleSignature).toList();
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(i.enfantNom, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        Text([i.ageTexte, i.session, 'inscrit le ${dateHeure(i.creeLe)}'].where((s) => s.isNotEmpty).join(' · '),
            style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 4, children: [
          Pastille.statut(i.statut),
          if (d.groupeDe(i) != null)
            Pastille('👥 ${d.groupeDe(i)!.nom}${d.groupeDe(i)!.animateurs.isEmpty ? '' : ' · ${d.groupeDe(i)!.animateurs.map(d.nomMembre).join(', ')}'}'),
          if (!i.partSeul) const Pastille('🚸 Ne part pas seul', fond: Color(0xFFFFF1D6), couleur: Color(0xFF9A6200)),
          if (i.partSeul) const Pastille('🚶 Peut partir seul'),
        ]),
        if (d.estAdmin) ...[const SizedBox(height: 14), _gestion()],
        if (i.alerteSante) _alerteSante(),
        const TitreSection('Contacts'),
        _contacts(),
        if (docs.isNotEmpty) ...[
          const TitreSection('Documents'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in docs)
              OutlinedButton.icon(
                onPressed: () => _ouvrirDocument(e.value),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(_libelle(e.key).replaceAll(RegExp(r'\s*\(PDF\)'), '')),
              ),
          ]),
        ],
        ..._sections(),
        const TitreSection('Déclaration'),
        Text('${texte(i.data['declarant_nom'])} a accepté : « ${texte(i.data['declaration_texte'])} »'),
        if (_urlSignature != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                decoration: BoxDecoration(border: Border.all(color: Couleurs.ligne), borderRadius: BorderRadius.circular(10), color: Colors.white),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(_urlSignature!)),
              ),
            ),
          ),
        const SizedBox(height: 30),
      ],
    );
  }
}
