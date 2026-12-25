import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

String texte(dynamic v) {
  if (v == null) return '';
  if (v is List) return v.join(', ');
  if (v == true) return 'Oui';
  if (v == false) return 'Non';
  return v.toString();
}

// ---------------------------------------------------------------- Inscription
class Inscription {
  final String id;
  final DateTime creeLe;
  final String session;
  final String enfantNom;
  final String email;
  String statut; // en_attente | valide | refuse
  bool paye;
  String note;
  double? tarifSpecial;
  final Json data;
  final Map<String, String> fichiers;

  Inscription({
    this.tarifSpecial,
    required this.id,
    required this.creeLe,
    required this.session,
    required this.enfantNom,
    required this.email,
    required this.statut,
    required this.paye,
    required this.note,
    required this.data,
    required this.fichiers,
  });

  factory Inscription.fromJson(Json j) => Inscription(
        id: j['id'] as String,
        creeLe: DateTime.parse(j['created_at'] as String).toLocal(),
        session: (j['session'] ?? '') as String,
        enfantNom: (j['enfant_nom'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        statut: (j['statut'] ?? 'en_attente') as String,
        paye: j['paye'] == true,
        note: (j['note'] ?? '') as String,
        tarifSpecial: (j['tarif_special'] as num?)?.toDouble(),
        data: Map<String, dynamic>.from((j['data'] ?? const {}) as Map),
        fichiers: ((j['fichiers'] ?? const {}) as Map).map((k, v) => MapEntry(k.toString(), v.toString())),
      );

  DateTime? get naissance => DateTime.tryParse(texte(data['enfant_naissance']));

  int? get age {
    final n = naissance;
    if (n == null) return null;
    final a = DateTime.now();
    var x = a.year - n.year;
    if (a.month < n.month || (a.month == n.month && a.day < n.day)) x--;
    return x;
  }

  String get ageTexte => age == null ? '' : '$age ans';

  bool get alerteSante =>
      data['allergies'] == 'Oui' || data['traitement'] == 'Oui' || data['antecedents'] == 'Oui';

  /// L'enfant peut-il partir seul ?
  bool get partSeul => data['part_seul'] == 'Oui';

  /// Personnes pouvant venir chercher l'enfant (parents + personnes autorisées).
  List<String> get personnesAutorisees {
    final l = <String>[];
    for (final k in ['pere_nom', 'mere_nom']) {
      final v = texte(data[k]).trim();
      if (v.isNotEmpty) l.add(v);
    }
    for (final ligne in texte(data['personnes_autorisees']).split(RegExp(r'[\n;]'))) {
      final v = ligne.trim();
      if (v.isNotEmpty) l.add(v);
    }
    return l;
  }

  String get telephonePrincipal {
    for (final k in ['mere_tel', 'pere_tel', 'urgence_tel']) {
      final v = texte(data[k]).trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }
}

const statutsInscription = {
  'en_attente': 'En attente',
  'valide': 'Validé',
  'refuse': 'Refusé',
};

// ---------------------------------------------------------------- Session
class SessionCentre {
  final String nom;
  final DateTime debut;
  final DateTime fin;
  final double tarif;

  SessionCentre({required this.nom, required this.debut, required this.fin, required this.tarif});

  factory SessionCentre.fromJson(Json j) => SessionCentre(
        nom: j['nom'] as String,
        debut: DateTime.parse(j['debut'] as String),
        fin: DateTime.parse(j['fin'] as String),
        tarif: (j['tarif'] as num?)?.toDouble() ?? 0,
      );

  List<DateTime> get jours {
    final l = <DateTime>[];
    for (var d = debut; !d.isAfter(fin); d = d.add(const Duration(days: 1))) {
      l.add(DateTime(d.year, d.month, d.day));
    }
    return l;
  }
}

// ---------------------------------------------------------------- Présence
class Presence {
  final String inscriptionId;
  final DateTime jour;
  String statut; // present | absent | excuse
  String? arrivee; // HH:MM:SS
  String? depart;
  String recuperePar;
  String note;

  Presence({
    required this.inscriptionId,
    required this.jour,
    required this.statut,
    this.arrivee,
    this.depart,
    this.recuperePar = '',
    this.note = '',
  });

  factory Presence.fromJson(Json j) => Presence(
        inscriptionId: j['inscription_id'] as String,
        jour: DateTime.parse(j['jour'] as String),
        statut: j['statut'] as String,
        arrivee: j['arrivee'] as String?,
        depart: j['depart'] as String?,
        recuperePar: (j['recupere_par'] ?? '') as String,
        note: (j['note'] ?? '') as String,
      );

  Json toJson() => {
        'inscription_id': inscriptionId,
        'jour': jourIso(jour),
        'statut': statut,
        'arrivee': arrivee,
        'depart': depart,
        'recupere_par': recuperePar,
        'note': note,
      };
}

// ---------------------------------------------------------------- Équipe
class Membre {
  final String userId;
  String nom;
  final String email;
  String role; // admin | animateur
  bool actif;

  Membre({required this.userId, required this.nom, required this.email, required this.role, required this.actif});

  factory Membre.fromJson(Json j) => Membre(
        userId: j['user_id'] as String,
        nom: (j['nom'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        role: (j['role'] ?? 'animateur') as String,
        actif: j['actif'] != false,
      );
}

const rolesLibelles = {'admin': 'Responsable', 'animateur': 'Animateur'};

// ---------------------------------------------------------------- Formulaire (libellés des questions)
class Champ {
  final String id;
  final String label;
  final String type;
  Champ(this.id, this.label, this.type);
}

class Etape {
  final String titre;
  final List<Champ> champs;
  Etape(this.titre, this.champs);
}

List<Etape> etapesDepuisFormulaire(Json? f) {
  final etapes = <Etape>[];
  final liste = (f?['etapes'] as List?) ?? const [];
  for (final e in liste) {
    final m = Map<String, dynamic>.from(e as Map);
    final champs = <Champ>[];
    for (final c in (m['champs'] as List? ?? const [])) {
      final cm = Map<String, dynamic>.from(c as Map);
      champs.add(Champ(cm['id'].toString(), (cm['label'] ?? cm['texte'] ?? cm['id']).toString(), (cm['type'] ?? 'text').toString()));
    }
    etapes.add(Etape((m['titre'] ?? '').toString(), champs));
  }
  return etapes;
}

// ---------------------------------------------------------------- Dates
String jourIso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String jourLong(DateTime d) => DateFormat('EEEE d MMMM', 'fr_FR').format(d);
String jourCourt(DateTime d) => DateFormat('EEE d', 'fr_FR').format(d);
String dateHeure(DateTime d) => DateFormat('dd/MM/yyyy HH:mm', 'fr_FR').format(d);
String heureMaintenant() => DateFormat('HH:mm:ss').format(DateTime.now());
String heureCourte(String? t) => (t == null || t.length < 5) ? '' : t.substring(0, 5).replaceFirst(':', 'h');

// ---------------------------------------------------------------- Groupes
class Groupe {
  final String id;
  final String session;
  String nom;
  String couleur; // hexadécimal sans « # », ex. F6A623
  int ordre;
  List<String> animateurs; // user_id des animateurs

  Groupe({required this.id, required this.session, required this.nom, required this.couleur, required this.ordre, required this.animateurs});

  factory Groupe.fromJson(Json j) => Groupe(
        id: j['id'] as String,
        session: (j['session'] ?? '') as String,
        nom: (j['nom'] ?? '') as String,
        couleur: (j['couleur'] ?? 'F6A623') as String,
        ordre: (j['ordre'] as num?)?.toInt() ?? 0,
        animateurs: ((j['centre_groupe_animateurs'] as List?) ?? const [])
            .map((a) => (a as Map)['user_id'].toString())
            .toList(),
      );
}

const couleursGroupes = ['F6A623', 'EF6F53', '2FA58F', '4A7BD0', '9B59B6', 'E84393', '00A8B5', '7F8C8D'];

// ---------------------------------------------------------------- Paiements
class Paiement {
  final String id;
  final int numero;
  final String inscriptionId;
  final double montant;
  final DateTime date;
  final String moyen;
  final String reference;
  final String note;

  Paiement({required this.id, required this.numero, required this.inscriptionId, required this.montant, required this.date,
      required this.moyen, this.reference = '', this.note = ''});

  factory Paiement.fromJson(Json j) => Paiement(
        id: j['id'] as String,
        numero: (j['numero'] as num?)?.toInt() ?? 0,
        inscriptionId: j['inscription_id'] as String,
        montant: (j['montant'] as num).toDouble(),
        date: DateTime.parse(j['date'] as String),
        moyen: (j['moyen'] ?? 'autre') as String,
        reference: (j['reference'] ?? '') as String,
        note: (j['note'] ?? '') as String,
      );

  String get numeroRecu => '${date.year}-${numero.toString().padLeft(4, '0')}';
}

const moyensPaiement = {
  'virement': 'Virement',
  'especes': 'Espèces',
  'cheque': 'Chèque',
  'carte': 'Carte bancaire',
  'autre': 'Autre',
};

String euros(double v) => NumberFormat.currency(locale: 'fr_FR', symbol: '€', decimalDigits: v % 1 == 0 ? 0 : 2).format(v);

/// Coordonnées de l'organisme (en-tête des reçus et attestations).
class Organisme {
  String nom, adresse, ville, telephone, email, siret, responsable;
  Organisme({this.nom = '', this.adresse = '', this.ville = '', this.telephone = '', this.email = '', this.siret = '', this.responsable = ''});

  factory Organisme.fromJson(Json j) => Organisme(
        nom: (j['nom'] ?? '').toString(),
        adresse: (j['adresse'] ?? '').toString(),
        ville: (j['ville'] ?? '').toString(),
        telephone: (j['telephone'] ?? '').toString(),
        email: (j['email'] ?? '').toString(),
        siret: (j['siret'] ?? '').toString(),
        responsable: (j['responsable'] ?? '').toString(),
      );

  Json toJson() => {'nom': nom, 'adresse': adresse, 'ville': ville, 'telephone': telephone, 'email': email, 'siret': siret, 'responsable': responsable};
}

// ---------------------------------------------------------------- Planning
class Activite {
  final String id;
  final String session;
  DateTime jour;
  String creneau; // matin | apres_midi | journee
  String? heureDebut; // HH:MM:SS
  String? heureFin;
  String titre;
  String lieu;
  String description;
  String materiel;
  bool sortie;
  List<String> groupes; // vide = tous les enfants
  List<String> animateurs;

  Activite({
    required this.id,
    required this.session,
    required this.jour,
    required this.creneau,
    this.heureDebut,
    this.heureFin,
    required this.titre,
    this.lieu = '',
    this.description = '',
    this.materiel = '',
    this.sortie = false,
    this.groupes = const [],
    this.animateurs = const [],
  });

  factory Activite.fromJson(Json j) => Activite(
        id: j['id'] as String,
        session: (j['session'] ?? '') as String,
        jour: DateTime.parse(j['jour'] as String),
        creneau: (j['creneau'] ?? 'matin') as String,
        heureDebut: j['heure_debut'] as String?,
        heureFin: j['heure_fin'] as String?,
        titre: (j['titre'] ?? '') as String,
        lieu: (j['lieu'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        materiel: (j['materiel'] ?? '') as String,
        sortie: j['sortie'] == true,
        groupes: ((j['groupes'] as List?) ?? const []).map((e) => e.toString()).toList(),
        animateurs: ((j['animateurs'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );

  Json toJson() => {
        'session': session,
        'jour': jourIso(jour),
        'creneau': creneau,
        'heure_debut': heureDebut,
        'heure_fin': heureFin,
        'titre': titre,
        'lieu': lieu,
        'description': description,
        'materiel': materiel,
        'sortie': sortie,
        'groupes': groupes,
        'animateurs': animateurs,
      };

  String get horaires {
    final d = heureCourte(heureDebut), f = heureCourte(heureFin);
    if (d.isEmpty && f.isEmpty) return '';
    if (f.isEmpty) return 'à partir de $d';
    if (d.isEmpty) return 'jusqu\'à $f';
    return '$d – $f';
  }

  int get ordre => (creneau == 'journee' ? 0 : creneau == 'matin' ? 1 : 2) * 10000 + _minutes(heureDebut);
  static int _minutes(String? t) => (t == null || t.length < 5) ? 0 : int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
}

const creneaux = {'matin': 'Matin', 'apres_midi': 'Après-midi', 'journee': 'Journée entière'};

// ---------------------------------------------------------------- Comptabilité
class CategorieCompta {
  final int id;
  final int compte;
  final String libelle;
  final String type; // depense | recette
  final int ordre;
  CategorieCompta({required this.id, required this.compte, required this.libelle, required this.type, required this.ordre});
  factory CategorieCompta.fromJson(Json j) => CategorieCompta(
        id: (j['id'] as num).toInt(),
        compte: (j['compte'] as num).toInt(),
        libelle: (j['libelle'] ?? '') as String,
        type: (j['type'] ?? 'depense') as String,
        ordre: (j['ordre'] as num?)?.toInt() ?? 0,
      );
}

class Justificatif {
  final String chemin;
  final String nom;
  Justificatif(this.chemin, this.nom);
  Json toJson() => {'chemin': chemin, 'nom': nom};
}

class OperationCompta {
  String id;
  DateTime date;
  String type; // depense | recette | transfert
  int? categorieId;
  String tresorerie; // banque | caisse (source pour un transfert)
  String? vers; // destination d'un transfert
  String moyen;
  String libelle;
  double montant;
  String? session;
  List<Justificatif> justificatifs;
  bool aRegulariser;
  String motif;
  String origine;

  OperationCompta({
    this.id = '',
    required this.date,
    required this.type,
    this.categorieId,
    this.tresorerie = 'banque',
    this.vers,
    this.moyen = '',
    this.libelle = '',
    required this.montant,
    this.session,
    List<Justificatif>? justificatifs,
    this.aRegulariser = false,
    this.motif = '',
    this.origine = 'saisie',
  }) : justificatifs = justificatifs ?? [];

  factory OperationCompta.fromJson(Json j) => OperationCompta(
        id: j['id'] as String,
        date: DateTime.parse(j['date'] as String),
        type: j['type'] as String,
        categorieId: (j['categorie_id'] as num?)?.toInt(),
        tresorerie: (j['tresorerie'] ?? 'banque') as String,
        vers: j['vers'] as String?,
        moyen: (j['moyen'] ?? '') as String,
        libelle: (j['libelle'] ?? '') as String,
        montant: (j['montant'] as num).toDouble(),
        session: j['session'] as String?,
        justificatifs: ((j['justificatifs'] as List?) ?? const [])
            .map((e) => Justificatif((e as Map)['chemin'].toString(), (e['nom'] ?? '').toString()))
            .toList(),
        aRegulariser: j['a_regulariser'] == true,
        motif: (j['motif'] ?? '') as String,
        origine: (j['origine'] ?? 'saisie') as String,
      );

  Json toJson() => {
        'date': jourIso(date),
        'type': type,
        'categorie_id': type == 'transfert' ? null : categorieId,
        'tresorerie': tresorerie,
        'vers': type == 'transfert' ? vers : null,
        'moyen': moyen,
        'libelle': libelle,
        'montant': montant,
        'session': session,
        'justificatifs': justificatifs.map((e) => e.toJson()).toList(),
        'a_regulariser': aRegulariser,
        'motif': motif,
      };

  /// Effet sur un compte de trésorerie (+ entrée, − sortie).
  double effetSur(String compte) {
    if (type == 'transfert') {
      if (tresorerie == compte) return -montant;
      if (vers == compte) return montant;
      return 0;
    }
    if (tresorerie != compte) return 0;
    return type == 'recette' ? montant : -montant;
  }
}

const moyensCompta = {
  'cb': 'Carte bancaire',
  'virement': 'Virement',
  'cheque': 'Chèque',
  'especes': 'Espèces',
  'prelevement': 'Prélèvement',
  '': 'Non précisé',
};

class ReglagesCompta {
  DateTime dateOuverture;
  double banque;
  double caisse;
  ReglagesCompta({required this.dateOuverture, required this.banque, required this.caisse});
  factory ReglagesCompta.fromJson(Json j) => ReglagesCompta(
        dateOuverture: DateTime.tryParse((j['date_ouverture'] ?? '').toString()) ?? DateTime(2025, 1, 1),
        banque: (j['banque'] as num?)?.toDouble() ?? 0,
        caisse: (j['caisse'] as num?)?.toDouble() ?? 0,
      );
  Json toJson() => {'date_ouverture': jourIso(dateOuverture), 'banque': banque, 'caisse': caisse};
}
