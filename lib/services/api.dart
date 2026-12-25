import 'dart:convert';
import 'dart:typed_data';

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

  // ------------------------------------------------------------ Paiements (responsables)
  static Future<List<Paiement>> paiements() async {
    final rows = await _db.from('centre_paiements').select().order('date').order('numero');
    return rows.map<Paiement>((r) => Paiement.fromJson(r)).toList();
  }

  static Future<Paiement> ajouterPaiement({
    required String inscriptionId,
    required double montant,
    required DateTime date,
    required String moyen,
    String reference = '',
    String note = '',
  }) async {
    final r = await _db
        .from('centre_paiements')
        .insert({'inscription_id': inscriptionId, 'montant': montant, 'date': jourIso(date), 'moyen': moyen, 'reference': reference, 'note': note})
        .select()
        .single();
    return Paiement.fromJson(r);
  }

  static Future<void> supprimerPaiement(String id) => _db.from('centre_paiements').delete().eq('id', id);

  static Future<void> changerTarifSpecial(String inscriptionId, double? tarif) =>
      _db.from('centre_inscriptions').update({'tarif_special': tarif}).eq('id', inscriptionId);

  /// Relit l'état « payé » calculé par la base après un paiement.
  static Future<bool> estPaye(String inscriptionId) async {
    final r = await _db.from('centre_inscriptions').select('paye').eq('id', inscriptionId).single();
    return r['paye'] == true;
  }

  static Future<Organisme> organisme() async {
    final r = await _db.from('centre_config').select('v').eq('k', 'organisme').maybeSingle();
    if (r == null) return Organisme();
    final v = r['v'];
    return Organisme.fromJson(Map<String, dynamic>.from(jsonDecode(v.toString()) as Map));
  }

  static Future<void> enregistrerOrganisme(Organisme o) =>
      _db.from('centre_config').upsert({'k': 'organisme', 'v': jsonEncode(o.toJson())});

  // ------------------------------------------------------------ Planning
  static Future<List<Activite>> activites() async {
    final rows = await _db.from('centre_activites').select().order('jour');
    return rows.map<Activite>((r) => Activite.fromJson(r)).toList();
  }

  static Future<Activite> enregistrerActivite(Activite a, {bool nouvelle = false}) async {
    final r = nouvelle
        ? await _db.from('centre_activites').insert(a.toJson()).select().single()
        : await _db.from('centre_activites').update(a.toJson()).eq('id', a.id).select().single();
    return Activite.fromJson(r);
  }

  static Future<void> supprimerActivite(String id) => _db.from('centre_activites').delete().eq('id', id);

  // ------------------------------------------------------------ Comptabilité (responsables)
  static const bucketCompta = 'centre-compta';

  static Future<List<CategorieCompta>> categoriesCompta() async {
    final rows = await _db.from('centre_compta_categories').select().eq('actif', true).order('ordre');
    return rows.map<CategorieCompta>((r) => CategorieCompta.fromJson(r)).toList();
  }

  static Future<List<OperationCompta>> operationsCompta() async {
    final tout = <OperationCompta>[];
    const page = 1000;
    for (var debut = 0;; debut += page) {
      final rows = await _db.from('centre_compta_operations').select().order('date').order('ligne_source').order('created_at').range(debut, debut + page - 1);
      tout.addAll(rows.map<OperationCompta>((r) => OperationCompta.fromJson(r)));
      if (rows.length < page) break;
    }
    return tout;
  }

  static Future<OperationCompta> enregistrerOperation(OperationCompta o) async {
    final r = o.id.isEmpty
        ? await _db.from('centre_compta_operations').insert({...o.toJson(), 'origine': 'saisie'}).select().single()
        : await _db.from('centre_compta_operations').update(o.toJson()).eq('id', o.id).select().single();
    return OperationCompta.fromJson(r);
  }

  static Future<void> supprimerOperation(OperationCompta o) async {
    if (o.justificatifs.isNotEmpty) {
      await _db.storage.from(bucketCompta).remove(o.justificatifs.map((j) => j.chemin).toList());
    }
    await _db.from('centre_compta_operations').delete().eq('id', o.id);
  }

  static Future<Justificatif> envoyerJustificatif(String operationId, Uint8List octets, String nom) async {
    final ext = nom.contains('.') ? nom.split('.').last.toLowerCase() : 'jpg';
    final type = switch (ext) { 'pdf' => 'application/pdf', 'png' => 'image/png', 'webp' => 'image/webp', 'heic' => 'image/heic', 'heif' => 'image/heif', _ => 'image/jpeg' };
    final propre = nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
    final chemin = '$operationId/${DateTime.now().millisecondsSinceEpoch}-$propre';
    await _db.storage.from(bucketCompta).uploadBinary(chemin, octets, fileOptions: FileOptions(contentType: type));
    return Justificatif(chemin, nom);
  }

  static Future<void> supprimerJustificatif(String chemin) => _db.storage.from(bucketCompta).remove([chemin]);

  static Future<String> lienJustificatif(String chemin) => _db.storage.from(bucketCompta).createSignedUrl(chemin, 300);

  static Future<ReglagesCompta> reglagesCompta() async {
    final r = await _db.from('centre_config').select('v').eq('k', 'compta').maybeSingle();
    if (r == null) return ReglagesCompta(dateOuverture: DateTime(2025, 1, 1), banque: 0, caisse: 0);
    return ReglagesCompta.fromJson(Map<String, dynamic>.from(jsonDecode(r['v'].toString()) as Map));
  }

  static Future<void> enregistrerReglagesCompta(ReglagesCompta r) =>
      _db.from('centre_config').upsert({'k': 'compta', 'v': jsonEncode(r.toJson())});

  // ------------------------------------------------------------ Groupes
  static Future<List<Groupe>> groupes() async {
    final rows = await _db.from('centre_groupes').select('*, centre_groupe_animateurs(user_id)').order('ordre').order('created_at');
    return rows.map<Groupe>((r) => Groupe.fromJson(r)).toList();
  }

  /// inscription_id -> groupe_id
  static Future<Map<String, String>> affectations() async {
    final rows = await _db.from('centre_groupe_enfants').select();
    return {for (final r in rows) r['inscription_id'].toString(): r['groupe_id'].toString()};
  }

  static Future<Groupe> creerGroupe(String session, String nom, String couleur, int ordre, List<String> animateurs) async {
    final r = await _db.from('centre_groupes').insert({'session': session, 'nom': nom, 'couleur': couleur, 'ordre': ordre}).select().single();
    final g = Groupe.fromJson(r);
    await _remplacerAnimateurs(g.id, animateurs);
    g.animateurs = animateurs;
    return g;
  }

  static Future<void> modifierGroupe(Groupe g) async {
    await _db.from('centre_groupes').update({'nom': g.nom, 'couleur': g.couleur, 'ordre': g.ordre}).eq('id', g.id);
    await _remplacerAnimateurs(g.id, g.animateurs);
  }

  static Future<void> _remplacerAnimateurs(String groupeId, List<String> animateurs) async {
    await _db.from('centre_groupe_animateurs').delete().eq('groupe_id', groupeId);
    if (animateurs.isNotEmpty) {
      await _db.from('centre_groupe_animateurs').insert([for (final u in animateurs) {'groupe_id': groupeId, 'user_id': u}]);
    }
  }

  static Future<void> supprimerGroupe(String id) => _db.from('centre_groupes').delete().eq('id', id);

  /// Place des enfants dans un groupe (null = « non répartis »).
  static Future<void> affecter(List<String> inscriptions, String? groupeId) async {
    if (inscriptions.isEmpty) return;
    if (groupeId == null) {
      await _db.from('centre_groupe_enfants').delete().inFilter('inscription_id', inscriptions);
    } else {
      await _db.from('centre_groupe_enfants').upsert([for (final i in inscriptions) {'inscription_id': i, 'groupe_id': groupeId}]);
    }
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
