import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// Une version plus récente disponible sur GitHub.
class InfoMiseAJour {
  final int numero;
  final String urlFichier;
  final DateTime date;
  InfoMiseAJour(this.numero, this.urlFichier, this.date);
}

/// Vérifie et installe les mises à jour publiées sur GitHub (onglet Releases).
class MiseAJour {
  /// Numéro de fabrication, fourni par GitHub Actions (--dart-define=BUILD_NUM=…).
  static const numeroActuel = int.fromEnvironment('BUILD_NUM', defaultValue: 0);
  static const _api = 'https://api.github.com/repos/faazik11/gestion-centre/releases/tags/derniere-version';

  static String? get plateforme {
    if (kIsWeb) return null;
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'mac';
    if (Platform.isAndroid) return 'android';
    return null;
  }

  static const _fichiers = {
    'windows': 'Centre-de-Loisirs-Windows.zip',
    'mac': 'Centre-de-Loisirs-Mac.zip',
    'android': 'Centre-de-Loisirs-Android.apk',
  };

  static bool get disponible => plateforme != null && numeroActuel > 0;

  /// Renvoie la nouvelle version si elle est plus récente que celle installée.
  static Future<InfoMiseAJour?> verifier() async {
    final p = plateforme;
    if (p == null || numeroActuel == 0) return null;
    try {
      final r = await http.get(Uri.parse(_api), headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final assets = (jsonDecode(r.body)['assets'] as List).cast<Map<String, dynamic>>();
      Map<String, dynamic>? trouver(String nom) {
        for (final a in assets) {
          if (a['name'] == nom) return a;
        }
        return null;
      }

      final version = trouver('version-$p.txt');
      final fichier = trouver(_fichiers[p]!);
      if (version == null || fichier == null) return null;
      final v = await http.get(Uri.parse(version['browser_download_url'] as String)).timeout(const Duration(seconds: 15));
      final numero = int.tryParse(v.body.trim()) ?? 0;
      if (numero <= numeroActuel) return null;
      return InfoMiseAJour(numero, fichier['browser_download_url'] as String, DateTime.parse(fichier['updated_at'] as String).toLocal());
    } catch (_) {
      return null;
    }
  }

  /// Télécharge et installe. Sur Windows et Mac, le logiciel se ferme puis se relance.
  static Future<void> installer(InfoMiseAJour m, void Function(double) progression) async {
    final p = plateforme;
    if (p == 'android') {
      await launchUrl(Uri.parse(m.urlFichier), mode: LaunchMode.externalApplication);
      return;
    }
    final dossierTemp = await Directory.systemTemp.createTemp('centre-maj-');
    final zip = File('${dossierTemp.path}${Platform.pathSeparator}mise-a-jour.zip');
    await _telecharger(m.urlFichier, zip, progression);

    if (p == 'windows') {
      final dossierAppli = File(Platform.resolvedExecutable).parent.path;
      final exe = File(Platform.resolvedExecutable).uri.pathSegments.last;
      String q(String v) => v.replaceAll("'", "''");
      final script = File('${dossierTemp.path}\\installer.ps1');
      final contenu = '''
\$ErrorActionPreference = 'Continue'
Start-Transcript -Path (Join-Path \$env:TEMP 'centre-loisirs-maj.log') -Force | Out-Null
\$p = $pid
while (Get-Process -Id \$p -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 300 }
Start-Sleep -Milliseconds 700
\$extrait = '${q(dossierTemp.path)}\\extrait'
Expand-Archive -LiteralPath '${q(zip.path)}' -DestinationPath \$extrait -Force
robocopy \$extrait '${q(dossierAppli)}' /E /R:5 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
Start-Process -FilePath '${q('$dossierAppli\\$exe')}' -WorkingDirectory '${q(dossierAppli)}'
Stop-Transcript | Out-Null
''';
      // UTF-8 avec BOM : sinon PowerShell lit mal les chemins accentués (« Téléchargements »…)
      await script.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(contenu)]);
      final racine = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      final powershell = File('$racine\\System32\\WindowsPowerShell\\v1.0\\powershell.exe').existsSync()
          ? '$racine\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'
          : 'powershell';
      await Process.start(
        powershell,
        ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', script.path],
        mode: ProcessStartMode.detached,
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      exit(0);
    }

    if (p == 'mac') {
      // …/Centre de Loisirs.app/Contents/MacOS/gestion_centre → …/Centre de Loisirs.app
      final bundle = File(Platform.resolvedExecutable).parent.parent.parent.path;
      String q(String s) => "'${s.replaceAll("'", "'\\''")}'";
      final script = File('${dossierTemp.path}/installer.sh');
      await script.writeAsString('''
#!/bin/bash
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
EXTRAIT=${q('${dossierTemp.path}/extrait')}
mkdir -p "\$EXTRAIT"
ditto -x -k ${q(zip.path)} "\$EXTRAIT"
NOUVEAU=\$(find "\$EXTRAIT" -maxdepth 1 -name "*.app" | head -n 1)
if [ -n "\$NOUVEAU" ]; then
  rm -rf ${q(bundle)}
  ditto "\$NOUVEAU" ${q(bundle)}
  xattr -dr com.apple.quarantine ${q(bundle)} 2>/dev/null
fi
open ${q(bundle)}
''');
      await Process.start('/bin/bash', [script.path], mode: ProcessStartMode.detached);
      exit(0);
    }
  }

  static Future<void> _telecharger(String url, File destination, void Function(double) progression) async {
    final client = http.Client();
    try {
      final reponse = await client.send(http.Request('GET', Uri.parse(url)));
      if (reponse.statusCode != 200) throw Exception('Téléchargement impossible (erreur ${reponse.statusCode})');
      final total = reponse.contentLength ?? 0;
      var recu = 0;
      final sortie = destination.openWrite();
      await for (final morceau in reponse.stream) {
        sortie.add(morceau);
        recu += morceau.length;
        if (total > 0) progression(recu / total);
      }
      await sortie.close();
    } finally {
      client.close();
    }
  }
}
