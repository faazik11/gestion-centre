# Gestion Centre de Loisirs

Logiciel de gestion du centre de loisirs (Flutter + Supabase) : inscriptions, présences, équipe, sessions. Paiements, planning et contacts parents arrivent dans les prochaines versions.

## Télécharger le logiciel
Onglet **Releases** → « Dernière version » :
- **Mac** : `Centre-de-Loisirs-Mac.zip`
- **Windows** : `Centre-de-Loisirs-Windows.zip`
- **Android** : `Centre-de-Loisirs-Android.apk`
- **iPhone** : https://faazik11.github.io/gestion-centre/ (Safari → Partager → Sur l'écran d'accueil)

Chaque envoi sur `main` vérifie le code et refabrique toutes les versions (onglet **Actions**).

## Rôles
- **Admin** : tout (statut, paiements, notes, suppression, équipe, sessions).
- **Animateur** : fiches des enfants (sans paiement, note interne ni n° de sécu), appel du jour.
Les droits sont appliqués par Supabase (RLS + fonctions), pas seulement à l'écran.

## Travailler sur le code
```bash
git clone https://github.com/faazik11/gestion-centre
cd gestion-centre
bash tool/preparer_plateformes.sh   # génère macos/, windows/, android/, web/
flutter run -d macos                # ou windows, chrome, un téléphone…
```

## Organisation
- `lib/main.dart` : démarrage, connexion
- `lib/screens/` : écrans (inscriptions, fiche, appel, équipe, sessions)
- `lib/services/api.dart` : accès Supabase
- `lib/services/donnees.dart` : données partagées entre écrans
- `lib/models.dart` : modèles

## Supabase (projet « Appli GDC »)
Tables `centre_inscriptions`, `centre_sessions`, `centre_presences`, `centre_membres`, `centre_config` ;
fonctions Edge `centre-equipe` (comptes de l'équipe) et `centre-admin` (admin web par code).
Le formulaire public des parents est dans le dépôt [`inscription`](https://github.com/faazik11/inscription).
