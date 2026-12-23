import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/commun.dart';

/// Copie un tableau dans le presse-papiers au format « tableur » (colonnes séparées
/// par des tabulations) : il suffit ensuite de coller dans Excel ou Google Sheets.
Future<void> copierTableau(BuildContext context, List<String> entetes, List<List<String>> lignes, {String quoi = 'Tableau'}) async {
  String cellule(String s) => s.replaceAll('\t', ' ').replaceAll('\r', ' ').replaceAll('\n', ' / ').trim();
  final texte = [entetes, ...lignes].map((l) => l.map(cellule).join('\t')).join('\n');
  await Clipboard.setData(ClipboardData(text: texte));
  if (context.mounted) {
    afficherMessage(context, '$quoi copié (${lignes.length} ligne(s)) : colle-le dans Excel ou Google Sheets.');
  }
}
