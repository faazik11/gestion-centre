import 'package:flutter/material.dart';

import '../services/api.dart';

// Couleurs du centre (les mêmes que le formulaire des parents)
class Couleurs {
  static const encre = Color(0xFF1F3B57);
  static const corail = Color(0xFFEF6F53);
  static const menthe = Color(0xFF2FA58F);
  static const soleil = Color(0xFFF6A623);
  static const fond = Color(0xFFF6F2EA);
  static const ligne = Color(0xFFE6DCCB);
  static const gris = Color(0xFF7B8796);
  static const erreur = Color(0xFFD64545);
}

ThemeData themeCentre() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Couleurs.encre,
    primary: Couleurs.encre,
    secondary: Couleurs.corail,
    surface: Colors.white,
    error: Couleurs.erreur,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Couleurs.fond,
    appBarTheme: const AppBarTheme(
      backgroundColor: Couleurs.encre,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Couleurs.ligne)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Couleurs.ligne)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Couleurs.ligne, width: 2)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Couleurs.soleil, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Couleurs.corail,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Couleurs.encre,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        side: const BorderSide(color: Couleurs.ligne, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xFFFFF1D6),
      selectedLabelTextStyle: TextStyle(fontWeight: FontWeight.w800, color: Couleurs.encre),
    ),
  );
}

/// Petite étiquette de couleur.
class Pastille extends StatelessWidget {
  final String texte;
  final Color fond;
  final Color couleur;
  const Pastille(this.texte, {super.key, this.fond = const Color(0xFFE3ECF7), this.couleur = Couleurs.encre});

  factory Pastille.statut(String statut) {
    switch (statut) {
      case 'valide':
        return const Pastille('Validé', fond: Color(0xFFE2F4EF), couleur: Color(0xFF18715F));
      case 'refuse':
        return const Pastille('Refusé', fond: Color(0xFFFDE4E4), couleur: Color(0xFFAA3333));
      default:
        return const Pastille('En attente', fond: Color(0xFFFFF1D6), couleur: Color(0xFF9A6200));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(99)),
        child: Text(texte, style: TextStyle(color: couleur, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}

/// Message centré (chargement, vide, erreur).
class MessageCentre extends StatelessWidget {
  final IconData icone;
  final String texte;
  final Widget? action;
  const MessageCentre({super.key, required this.icone, required this.texte, this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icone, size: 48, color: Couleurs.gris),
            const SizedBox(height: 12),
            Text(texte, textAlign: TextAlign.center, style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700)),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

void afficherMessage(BuildContext context, String texte, {bool erreur = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(texte),
    backgroundColor: erreur ? Couleurs.erreur : Couleurs.encre,
    behavior: SnackBarBehavior.floating,
  ));
}

void afficherErreur(BuildContext context, Object e) => afficherMessage(context, messageErreur(e), erreur: true);

Future<bool> confirmer(BuildContext context, String titre, String texte, {String bouton = 'Confirmer', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titre),
      content: Text(texte),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuler')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Couleurs.erreur) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(bouton),
        ),
      ],
    ),
  );
  return r == true;
}

/// Titre de section dans une fiche.
class TitreSection extends StatelessWidget {
  final String texte;
  const TitreSection(this.texte, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 8),
        child: Text(texte.toUpperCase(),
            style: const TextStyle(fontSize: 13, letterSpacing: .6, fontWeight: FontWeight.w800, color: Color(0xFF3D5A78))),
      );
}

/// Ligne « libellé : valeur ».
class LigneInfo extends StatelessWidget {
  final String libelle;
  final String valeur;
  const LigneInfo(this.libelle, this.valeur, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: LayoutBuilder(builder: (context, c) {
          final large = c.maxWidth > 520;
          final l = Text(libelle, style: const TextStyle(color: Couleurs.gris, fontWeight: FontWeight.w700, fontSize: 13));
          final v = SelectableText(valeur, style: const TextStyle(fontWeight: FontWeight.w600));
          return large
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: c.maxWidth * .4, child: l), Expanded(child: v)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [l, const SizedBox(height: 2), v]);
        }),
      );
}
