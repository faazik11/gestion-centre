import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;

import '../config.dart';
import '../models.dart';

/// Accès aux données du centre dans Supabase.
class Api {
  Api._();
  static SupabaseClient get _db => Supabase.instance.client;

  static User? get utilisateur => _db.auth.currentUser;

  // ------------------------------------------------------------ Connexion
  static Future<void> connexion(String email, String motDePasse) =>
      _db.auth.signInWithPassword(email: email.trim(), password: motDePasse);

  static Future<void> deconnexion() => _db.auth.signOut();

  /// Rôle de l'utilisateur connecté dans le centre : 'admin', 'animateur' ou null.
  static Future<String?> monRole() async {
    final r = await _db.rpc('centre_role');
    return r as String?;
  }

  // ------------------------------------------------------------ Formulaire / sessions
  static Future<List<Etape>> etapesFormulaire() async {
    try {
      final f = await _db.rpc('centre_lire_formulaire');
      if (f is Map) return etapesDepuisFormulaire(Map<String, dynamic>.from(f));
    } catch (_) {}
    return [];
  }

  static Future<List<SessionCentre>> sessions() async {
    final rows = await _db.from('centre_sessions').select().order('debut', ascending: false);
    return rows.map<SessionCentre>((r) => SessionCentre.fromJson(r)).toList();
  }

  static Future<void> enregistrerSession(SessionCentre s, {String? ancienNom}) async {
    final ligne = {'nom': s.nom, 'debut': jourIso(s.debut), 'fin': jourIso(s.fin), 'tarif': s.tarif};
    if (ancienNom != null && ancienNom != s.nom) {
      await _db.from('centre_sessions').update(ligne).eq('nom', ancienNom);
    } else {
      await _db.from('centre_sessions').upsert(ligne);
    }
  }

  // ------------------------------------------------------------ Inscriptions
  static Future<List<Inscription>> inscriptions() async {
    final r = await _db.rpc('centre_liste_inscriptions');
    return (r as List).map((e) => Inscription.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  static Future<void> modifierInscription(Inscription i) => _db
      .from('centre_inscriptions')
      .update({'statut': i.statut, 'paye': i.paye, 'note': i.note}).eq('id', i.id);

  static Future<void> supprimerInscription(Inscription i) async {
    if (i.fichiers.isNotEmpty) {
      await _db.storage.from(bucketDocuments).remove(i.fichiers.values.toList());
    }
    await _db.from('centre_inscriptions').delete().eq('id', i.id);
  }

  static Future<String> lienDocument(String chemin) =>
      _db.storage.from(bucketDocuments).createSignedUrl(chemin, 300);

  // ------------------------------------------------------------ Présences
  /// Présences d'un jour, mises à jour en direct quand un collègue pointe.
  static Stream<List<Presence>> presencesDuJour(DateTime jour) => _db
      .from('centre_presences')
      .stream(primaryKey: ['inscription_id', 'jour'])
      .eq('jour', jourIso(jour))
      .map((rows) => rows.map(Presence.fromJson).toList());

  static Future<void> enregistrerPresence(Presence p) =>
      _db.from('centre_presences').upsert(p.toJson(), onConflict: 'inscription_id,jour');

  static Future<void> effacerPresence(Presence p) => _db
      .from('centre_presences')
      .delete()
      .eq('inscription_id', p.inscriptionId)
      .eq('jour', jourIso(p.jour));

  static Future<List<Presence>> presencesEntre(DateTime debut, DateTime fin) async {
    final rows = await _db
        .from('centre_presences')
        .select()
        .gte('jour', jourIso(debut))
        .lte('jour', jourIso(fin));
    return rows.map<Presence>((r) => Presence.fromJson(r)).toList();
  }

  // ------------------------------------------------------------ Équipe
  static Future<List<Membre>> membres() async {
    final rows = await _db.from('centre_membres').select().order('nom');
    return rows.map<Membre>((r) => Membre.fromJson(r)).toList();
  }

  static Future<Map<String, dynamic>> _equipe(Map<String, dynamic> corps) async {
    final r = await _db.functions.invoke('centre-equipe', body: corps);
    final d = r.data;
    if (d is Map && d['error'] != null) throw Exception(d['error']);
    return d is Map ? Map<String, dynamic>.from(d) : {};
  }

  static Future<bool> ajouterMembre({
    required String email,
    required String nom,
    required String role,
    String motDePasse = '',
  }) async {
    final r = await _equipe({'action': 'ajouter', 'email': email, 'nom': nom, 'role': role, 'mot_de_passe': motDePasse});
    return r['cree'] == true;
  }

  static Future<void> modifierMembre(Membre m) =>
      _equipe({'action': 'modifier', 'user_id': m.userId, 'role': m.role, 'actif': m.actif, 'nom': m.nom});

  static Future<void> changerMotDePasse(String userId, String mdp) =>
      _equipe({'action': 'mot_de_passe', 'user_id': userId, 'mot_de_passe': mdp});
}

/// Message d'erreur lisible pour l'utilisateur.
String messageErreur(Object e) {
  if (e is AuthException) {
    if (e.message.toLowerCase().contains('invalid login')) return 'E-mail ou mot de passe incorrect.';
    return e.message;
  }
  if (e is PostgrestException) return e.message;
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'Erreur ${e.status}';
  }
  if (e is StorageException) return e.message;
  final s = e.toString();
  return s.startsWith('Exception: ') ? s.substring(11) : s;
}
