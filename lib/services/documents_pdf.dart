import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext, MaterialPageRoute, Navigator, Scaffold, AppBar, Text;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models.dart';

/// Génère les reçus et attestations en PDF.
class DocumentsPdf {
  static pw.ThemeData? _theme;

  static Future<pw.ThemeData> _themePolice() async {
    if (_theme != null) return _theme!;
    final normal = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans.ttf'));
    final gras = pw.Font.ttf(await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    return _theme = pw.ThemeData.withFont(base: normal, bold: gras);
  }

  static final _date = DateFormat('dd/MM/yyyy', 'fr_FR');
  static final _dateLongue = DateFormat('d MMMM yyyy', 'fr_FR');
  static const _encre = PdfColor.fromInt(0xFF1F3B57);
  static const _gris = PdfColor.fromInt(0xFF7B8796);
  static const _fond = PdfColor.fromInt(0xFFF6F2EA);

  static String _parent(Inscription i) {
    for (final k in ['declarant_nom', 'mere_nom', 'pere_nom']) {
      final v = texte(i.data[k]).trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static String _naissance(Inscription i) => i.naissance == null ? '' : ', né(e) le ${_date.format(i.naissance!)}';

  static pw.Widget _entete(Organisme o) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 12),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _encre, width: 2))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(o.nom.isEmpty ? 'Centre de loisirs' : o.nom, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _encre)),
              if (o.adresse.isNotEmpty) pw.Text(o.adresse, style: const pw.TextStyle(fontSize: 10)),
              if (o.ville.isNotEmpty && !o.adresse.contains(o.ville)) pw.Text(o.ville, style: const pw.TextStyle(fontSize: 10)),
              pw.Text([o.telephone, o.email].where((s) => s.isNotEmpty).join('  ·  '), style: const pw.TextStyle(fontSize: 10)),
              if (o.siret.isNotEmpty) pw.Text('SIRET : ${o.siret}', style: const pw.TextStyle(fontSize: 10, color: _gris)),
            ]),
          ),
        ]),
      );

  static pw.Widget _tableauPaiements(List<Paiement> ps) => pw.TableHelper.fromTextArray(
        headers: ['Date', 'Moyen de paiement', 'Référence', 'Montant'],
        data: [for (final p in ps) [_date.format(p.date), moyensPaiement[p.moyen] ?? p.moyen, p.reference, euros(p.montant)]],
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
        headerDecoration: const pw.BoxDecoration(color: _encre),
        cellStyle: const pw.TextStyle(fontSize: 10),
        cellAlignments: {3: pw.Alignment.centerRight},
        border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      );

  static pw.Widget _signature(Organisme o) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('Fait à ${o.ville.isEmpty ? '…………………' : o.ville}, le ${_dateLongue.format(DateTime.now())}'),
          pw.SizedBox(height: 6),
          pw.Text(o.responsable.isEmpty ? 'Le responsable du centre' : '${o.responsable}, responsable du centre'),
          pw.SizedBox(height: 50),
          pw.Text('Signature et cachet', style: const pw.TextStyle(color: _gris, fontSize: 9)),
        ]),
      );

  static Future<pw.Document> _document() async => pw.Document(theme: await _themePolice(), author: 'Centre de loisirs');

  static pw.Page _page(List<pw.Widget> contenu) => pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: contenu),
      );

  // ---------------------------------------------------------------- Reçu
  static Future<Uint8List> recu({
    required Organisme organisme,
    required Inscription inscription,
    required Paiement paiement,
    required SessionCentre? session,
    required double du,
    required double totalRecu,
  }) async {
    final doc = await _document();
    final reste = (du - totalRecu) < 0 ? 0.0 : du - totalRecu;
    doc.addPage(_page([
      _entete(organisme),
      pw.SizedBox(height: 28),
      pw.Text('REÇU DE PAIEMENT', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _encre)),
      pw.Text('N° ${paiement.numeroRecu}  ·  du ${_date.format(paiement.date)}', style: const pw.TextStyle(color: _gris)),
      pw.SizedBox(height: 22),
      pw.Text('Reçu de : ${_parent(inscription).isEmpty ? '…………………………' : _parent(inscription)}'),
      pw.SizedBox(height: 4),
      pw.Text('Pour l\'inscription de : ${inscription.enfantNom}${_naissance(inscription)}'),
      pw.SizedBox(height: 4),
      pw.Text('Accueil de loisirs : ${session == null ? inscription.session : '${session.nom} (du ${_date.format(session.debut)} au ${_date.format(session.fin)})'}'),
      pw.SizedBox(height: 20),
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(color: _fond, borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text('Somme reçue (${moyensPaiement[paiement.moyen] ?? paiement.moyen}${paiement.reference.isEmpty ? '' : ' – ${paiement.reference}'})')),
          pw.Text(euros(paiement.montant), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        ]),
      ),
      pw.SizedBox(height: 14),
      pw.Text('Montant du séjour : ${euros(du)}   ·   Total réglé à ce jour : ${euros(totalRecu)}   ·   Reste à payer : ${euros(reste)}',
          style: const pw.TextStyle(fontSize: 10, color: _gris)),
      pw.SizedBox(height: 40),
      _signature(organisme),
    ]));
    return doc.save();
  }

  // ---------------------------------------------------------------- Attestation
  static Future<Uint8List> attestation({
    required Organisme organisme,
    required Inscription inscription,
    required SessionCentre? session,
    required List<DateTime> joursPresents,
    required List<Paiement> paiements,
    required double du,
  }) async {
    final doc = await _document();
    final total = paiements.fold(0.0, (t, p) => t + p.montant);
    final jours = [...joursPresents]..sort();
    final nomOrg = organisme.nom.isEmpty ? 'le centre de loisirs' : organisme.nom;
    final periode = session == null
        ? inscription.session
        : 'du ${_dateLongue.format(session.debut)} au ${_dateLongue.format(session.fin)}';
    doc.addPage(_page([
      _entete(organisme),
      pw.SizedBox(height: 28),
      pw.Center(child: pw.Text('ATTESTATION DE PRÉSENCE ET DE PAIEMENT', style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _encre))),
      pw.SizedBox(height: 26),
      pw.Text(
        'Je soussigné(e) ${organisme.responsable.isEmpty ? '……………………………' : organisme.responsable}, responsable de l\'accueil de loisirs organisé par $nomOrg, '
        'atteste que l\'enfant ${inscription.enfantNom}${_naissance(inscription)}, a été accueilli(e) au centre de loisirs $periode.',
        style: const pw.TextStyle(lineSpacing: 4),
      ),
      pw.SizedBox(height: 14),
      pw.Text(
        jours.isEmpty
            ? 'Aucune journée de présence n\'est enregistrée pour cette période.'
            : 'Nombre de journées de présence : ${jours.length} (${jours.map((j) => DateFormat('EEE d MMM', 'fr_FR').format(j)).join(', ')}).',
        style: const pw.TextStyle(lineSpacing: 4),
      ),
      pw.SizedBox(height: 14),
      if (paiements.isNotEmpty) ...[
        pw.Text(
          'Les frais de séjour, d\'un montant de ${euros(du)}, ont été réglés${_parent(inscription).isEmpty ? '' : ' par ${_parent(inscription)}'} '
          'pour un total de ${euros(total)}, selon le détail ci-dessous :',
          style: const pw.TextStyle(lineSpacing: 4),
        ),
        pw.SizedBox(height: 10),
        _tableauPaiements(paiements),
      ] else
        pw.Text(
          inscription.paye
              ? 'Les frais de séjour, d\'un montant de ${euros(du)}, ont été intégralement réglés.'
              : 'Aucun paiement n\'est enregistré à ce jour pour ce séjour.',
        ),
      pw.SizedBox(height: 22),
      pw.Text('Attestation délivrée à la demande de l\'intéressé(e) pour servir et valoir ce que de droit.', style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 36),
      _signature(organisme),
    ]));
    return doc.save();
  }

  /// Ouvre l'aperçu du PDF avec les boutons Imprimer / Enregistrer / Partager.
  static void apercu(BuildContext context, String titre, String nomFichier, Future<Uint8List> Function() generer) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(titre)),
        body: PdfPreview(
          build: (_) => generer(),
          pdfFileName: nomFichier,
          canChangeOrientation: false,
          canChangePageFormat: false,
          canDebug: false,
          initialPageFormat: PdfPageFormat.a4,
        ),
      ),
    ));
  }
}

/// Listes imprimables (groupes, feuille d'appel).
class ListesPdf {
  static const _encre = PdfColor.fromInt(0xFF1F3B57);
  static const _gris = PdfColor.fromInt(0xFF7B8796);

  static String _tel(Inscription i) {
    final l = <String>[];
    for (final (n, t) in [('mere_nom', 'mere_tel'), ('pere_nom', 'pere_tel')]) {
      final tel = texte(i.data[t]).trim();
      if (tel.isNotEmpty) l.add('${texte(i.data[n]).split(' ').first} $tel');
    }
    return l.join('\n');
  }

  static String _sante(Inscription i) {
    final l = <String>[];
    if (i.data['allergies'] == 'Oui') l.add('Allergie : ${texte(i.data['allergies_details'])}');
    if (i.data['traitement'] == 'Oui') l.add('Traitement : ${texte(i.data['traitement_details'])}');
    if (i.data['antecedents'] == 'Oui') l.add('Antécédents : ${texte(i.data['antecedents_details'])}');
    return l.join('\n');
  }

  /// Fiche d'un groupe : enfants, santé, contacts, autorisations.
  static Future<Uint8List> listeGroupe({
    required String titre,
    required String sousTitre,
    required List<Inscription> enfants,
  }) async {
    final doc = pw.Document(theme: await DocumentsPdf._themePolice());
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 10),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(child: pw.Text(titre, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _encre))),
          pw.Text(sousTitre, style: const pw.TextStyle(color: _gris, fontSize: 10)),
        ]),
      ),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Document confidentiel — page ${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _gris)),
      ),
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: ['Enfant', 'Âge', 'Santé / à surveiller', 'Parents', 'Urgence', 'Part seul', 'Repas', 'Photos'],
          data: [
            for (final i in enfants)
              [
                i.enfantNom,
                i.ageTexte,
                _sante(i),
                _tel(i),
                [texte(i.data['urgence_nom']), texte(i.data['urgence_tel'])].where((s) => s.trim().isNotEmpty).join('\n'),
                i.partSeul ? 'Oui' : 'NON',
                i.data['mange_sur_place'] == 'Oui' ? 'Oui' : 'Non',
                texte(i.data['droit_image']).toLowerCase().contains('refuse') ? 'NON' : 'Oui',
              ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: _encre),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(2.2), 1: const pw.FlexColumnWidth(.8), 2: const pw.FlexColumnWidth(3),
            3: const pw.FlexColumnWidth(2.4), 4: const pw.FlexColumnWidth(2.2), 5: const pw.FlexColumnWidth(.9),
            6: const pw.FlexColumnWidth(.8), 7: const pw.FlexColumnWidth(.8),
          },
          border: pw.TableBorder.all(color: PdfColors.grey400, width: .5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF7F4EE)),
        ),
      ],
    ));
    return doc.save();
  }

  /// Feuille d'appel papier : une ligne par enfant, une case par jour.
  static Future<Uint8List> feuilleAppel({
    required String titre,
    required List<DateTime> jours,
    required List<Inscription> enfants,
  }) async {
    final doc = pw.Document(theme: await DocumentsPdf._themePolice());
    final f = DateFormat('EEE d', 'fr_FR');
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 10),
        child: pw.Text(titre, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _encre)),
      ),
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: ['Enfant', for (final j in jours) f.format(j), 'Remarques'],
          data: [for (final i in enfants) [i.enfantNom + (i.alerteSante ? '  ⚠' : ''), for (final _ in jours) '', '']],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: _encre),
          cellStyle: const pw.TextStyle(fontSize: 9.5),
          cellHeight: 20,
          columnWidths: {0: const pw.FlexColumnWidth(3), for (var k = 1; k <= jours.length; k++) k: const pw.FlexColumnWidth(1), jours.length + 1: const pw.FlexColumnWidth(2.5)},
          border: pw.TableBorder.all(color: PdfColors.grey500, width: .6),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        ),
      ],
    ));
    return doc.save();
  }
}
