#!/usr/bin/env bash
# Génère les dossiers des plateformes (macOS, Windows, Android, web) puis applique
# les réglages du logiciel (nom affiché, accès réseau…) via tool/reglages.py.
set -euo pipefail
flutter create --platforms=web,android,macos,windows --project-name gestion_centre --org fr.centreloisirs . > /dev/null
PY=python3
command -v python3 > /dev/null 2>&1 || PY=python
"$PY" tool/reglages.py
flutter pub get > /dev/null
dart run flutter_launcher_icons > /dev/null && echo "Icônes générées."
