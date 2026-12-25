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
      await _installerWindows(zip, dossierTemp);
      return;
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

  /// Windows : on décompresse, on remplace les fichiers (un fichier en cours d'utilisation
  /// peut être renommé, pas écrasé), puis on relance la nouvelle version.
  static Future<void> _installerWindows(File zip, Directory dossierTemp) async {
    final exe = File(Platform.resolvedExecutable);
    final dossierAppli = exe.parent;
    final extrait = Directory('${dossierTemp.path}\\extrait')..createSync(recursive: true);
    final racine = Platform.environment['SystemRoot'] ?? r'C:\Windows';

    // 1. Décompression (tar.exe est inclus dans Windows 10 et 11 ; sinon PowerShell)
    var ok = false;
    final tar = '$racine\\System32\\tar.exe';
    if (File(tar).existsSync()) {
      final r = await Process.run(tar, ['-xf', zip.path, '-C', extrait.path]);
      ok = r.exitCode == 0;
    }
    if (!ok) {
      final r = await Process.run('$racine\\System32\\WindowsPowerShell\\v1.0\\powershell.exe', [
        '-NoProfile',
        '-Command',
        "Expand-Archive -LiteralPath '${zip.path.replaceAll("'", "''")}' -DestinationPath '${extrait.path.replaceAll("'", "''")}' -Force",
      ]);
      ok = r.exitCode == 0;
      if (!ok) throw Exception('Impossible de décompresser la mise à jour : ${r.stderr}');
    }
    final nouvelExe = File('${extrait.path}\\${exe.uri.pathSegments.last}');
    if (!nouvelExe.existsSync()) throw Exception('Fichier de mise à jour incomplet.');

    // 2. Remplacement des fichiers
    final fichiers = extrait.listSync(recursive: true).whereType<File>();
    for (final f in fichiers) {
      final relatif = f.path.substring(extrait.path.length + 1);
      final cible = File('${dossierAppli.path}\\$relatif');
      cible.parent.createSync(recursive: true);
      if (cible.existsSync()) {
        try {
          cible.deleteSync();
        } catch (_) {
          // fichier en cours d'utilisation (le logiciel lui-même) : on le met de côté
          final ancien = File('${cible.path}.ancien');
          try {
            if (ancien.existsSync()) ancien.deleteSync();
            cible.renameSync(ancien.path);
          } catch (_) {
            cible.renameSync('${cible.path}.${DateTime.now().millisecondsSinceEpoch}.ancien');
          }
        }
      }
      f.copySync(cible.path);
    }

    // 3. Relance
    await Process.start(exe.path, const [], workingDirectory: dossierAppli.path, mode: ProcessStartMode.detached);
    exit(0);
  }

  /// Supprime les fichiers « .ancien » laissés par une mise à jour (appelé au démarrage).
  static void nettoyer() {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final dossier = File(Platform.resolvedExecutable).parent;
      for (final f in dossier.listSync(recursive: true).whereType<File>()) {
        if (f.path.endsWith('.ancien')) {
          try {
            f.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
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
