import 'package:flutter/foundation.dart';

import '../models.dart';
import 'api.dart';

/// Données partagées par tous les écrans du logiciel.
class Donnees extends ChangeNotifier {
  final String role;
  Donnees(this.role);

  bool get estAdmin => role == 'admin';

  List<Inscription> inscriptions = [];
  List<SessionCentre> sessions = [];
  List<Etape> etapes = [];
  List<Groupe> groupes = [];
  Map<String, String> affectations = {}; // inscription_id -> groupe_id
  List<Membre> membres = [];
  String? sessionChoisie; // null = toutes
  bool chargement = false;
  String? erreur;

  SessionCentre? get session {
    for (final s in sessions) {
      if (s.nom == sessionChoisie) return s;
    }
    return null;
  }

  /// Toutes les sessions connues (table des sessions + celles des inscriptions).
  List<String> get nomsSessions {
    final noms = <String>{...sessions.map((s) => s.nom), ...inscriptions.map((i) => i.session)};
    return noms.where((n) => n.isNotEmpty).toList();
  }

  List<Inscription> get inscriptionsSession =>
      sessionChoisie == null ? inscriptions : inscriptions.where((i) => i.session == sessionChoisie).toList();

  Future<void> charger() async {
    chargement = true;
    erreur = null;
    notifyListeners();
    try {
      final r = await Future.wait([Api.inscriptions(), Api.sessions(), Api.etapesFormulaire(), Api.groupes(), Api.affectations(), Api.membres()]);
      inscriptions = r[0] as List<Inscription>;
      sessions = r[1] as List<SessionCentre>;
      etapes = r[2] as List<Etape>;
      groupes = r[3] as List<Groupe>;
      affectations = r[4] as Map<String, String>;
      membres = r[5] as List<Membre>;
      inscriptions.sort((a, b) => a.enfantNom.toLowerCase().compareTo(b.enfantNom.toLowerCase()));
      if (sessionChoisie == null || !nomsSessions.contains(sessionChoisie)) {
        sessionChoisie = _sessionParDefaut();
      }
    } catch (e) {
      erreur = messageErreur(e);
    } finally {
      chargement = false;
      notifyListeners();
    }
  }

  /// Session en cours aujourd'hui, sinon la plus récente.
  String? _sessionParDefaut() {
    final auj = DateTime.now();
    final j = DateTime(auj.year, auj.month, auj.day);
    for (final s in sessions) {
      if (!j.isBefore(s.debut) && !j.isAfter(s.fin)) return s.nom;
    }
    if (sessions.isNotEmpty) return sessions.first.nom;
    return nomsSessions.isNotEmpty ? nomsSessions.first : null;
  }

  void choisirSession(String? nom) {
    sessionChoisie = nom;
    notifyListeners();
  }

  void inscriptionModifiee() => notifyListeners();

  /// Groupes de la session choisie.
  List<Groupe> get groupesSession => groupes.where((g) => g.session == sessionChoisie).toList();

  Groupe? groupeDe(Inscription i) {
    final id = affectations[i.id];
    for (final g in groupes) {
      if (g.id == id) return g;
    }
    return null;
  }

  Membre? membre(String userId) {
    for (final m in membres) {
      if (m.userId == userId) return m;
    }
    return null;
  }

  String nomMembre(String userId) {
    final m = membre(userId);
    if (m == null) return '?';
    return m.nom.isNotEmpty ? m.nom : m.email;
  }

  /// Groupes dont l'utilisateur connecté est animateur (session choisie).
  List<Groupe> mesGroupes(String? userId) =>
      userId == null ? [] : groupesSession.where((g) => g.animateurs.contains(userId)).toList();

  void groupesModifies() => notifyListeners();

  void inscriptionSupprimee(Inscription i) {
    inscriptions.removeWhere((x) => x.id == i.id);
    notifyListeners();
  }
}
