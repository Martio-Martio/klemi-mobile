import 'feed_item.dart';

/// Créateur / enseignant que l'on peut suivre.
class Createur {
  final String id;
  final String pseudo;
  final String nom;
  final String etablissement;
  final String initiales;
  final int abonnes;
  final int contenus;
  final String bio;

  const Createur({
    required this.id,
    required this.pseudo,
    required this.nom,
    required this.etablissement,
    required this.initiales,
    required this.abonnes,
    required this.contenus,
    required this.bio,
  });
}

/// Contenu résumé (liste compacte) : utilisé dans Mes cours, Abonnements,
/// Explorer, profil créateur, notifications.
class ContenuResume {
  final String id;
  final TypeContenu type;
  final String titre;
  final String meta; // « Quiz · 10 questions · FR »
  final String createurId;
  final String createurPseudo;
  final String matiere;
  final DateTime publieLe;
  final bool fait;
  final bool horsLigne;
  final int position;
  final String? langueAudio;

  const ContenuResume({
    required this.id,
    required this.type,
    required this.titre,
    required this.meta,
    required this.createurId,
    this.createurPseudo = '',
    this.matiere = '',
    required this.publieLe,
    this.fait = false,
    this.horsLigne = false,
    this.position = 0,
    this.langueAudio,
  });
}

/// Chapitre d'un cours (onglet « Mes cours »).
class Chapitre {
  final String titre;
  final List<ContenuResume> contenus;
  const Chapitre(this.titre, this.contenus);
}

/// Classe ou groupe auquel l'élève est rattaché.
class Cours {
  final String id;
  final String matiere;
  final String classe;
  final String enseignantId;
  final Createur enseignant;
  final List<Chapitre> chapitres;

  const Cours({
    required this.id,
    required this.matiere,
    required this.classe,
    required this.enseignantId,
    required this.enseignant,
    required this.chapitres,
  });

  factory Cours.depuisJson(Map<String, dynamic> json) {
    final enseignant = CreateurJson.depuisJson(
      (json['enseignant'] as Map).cast<String, dynamic>(),
    );
    return Cours(
      id: json['id'] as String? ?? '',
      matiere: json['matiere'] as String? ?? '',
      classe: json['classe'] as String? ?? '',
      enseignantId: enseignant.id,
      enseignant: enseignant,
      chapitres: ((json['chapitres'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(
            (chapitre) => Chapitre(
              chapitre['titre'] as String? ?? '',
              ((chapitre['contenus'] as List?) ?? const [])
                  .cast<Map<String, dynamic>>()
                  .map(
                    (contenu) => ContenuResumeJson.depuisJson(
                      contenu,
                      createurId: enseignant.id,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  int get total => chapitres.fold(0, (n, c) => n + c.contenus.length);
  int get faits =>
      chapitres.fold(0, (n, c) => n + c.contenus.where((x) => x.fait).length);
}

class Commentaire {
  final String id;
  final String contentId;
  final TypeContenu contentType;
  final String userId;
  final String? parentId;
  final String auteur;
  final String initiales;
  final String texte;
  final DateTime createdAt;
  final int likes;
  final bool likedByMe;
  final int nbReponses;
  final bool enseignant;
  const Commentaire({
    this.id = '',
    required this.contentId,
    required this.contentType,
    this.userId = '',
    this.parentId,
    required this.auteur,
    required this.initiales,
    required this.texte,
    required this.createdAt,
    this.likes = 0,
    this.likedByMe = false,
    this.nbReponses = 0,
    this.enseignant = false,
  });

  String get ilYA {
    final duree = DateTime.now().difference(createdAt);
    if (duree.inMinutes < 1) return 'à l’instant';
    if (duree.inHours < 1) return '${duree.inMinutes} min';
    if (duree.inDays < 1) return '${duree.inHours} h';
    return '${duree.inDays} j';
  }

  Commentaire copier({int? likes, bool? likedByMe, int? nbReponses}) =>
      Commentaire(
        id: id,
        contentId: contentId,
        contentType: contentType,
        userId: userId,
        parentId: parentId,
        auteur: auteur,
        initiales: initiales,
        texte: texte,
        createdAt: createdAt,
        likes: likes ?? this.likes,
        likedByMe: likedByMe ?? this.likedByMe,
        nbReponses: nbReponses ?? this.nbReponses,
        enseignant: enseignant,
      );

  factory Commentaire.depuisJson(Map<String, dynamic> json) => Commentaire(
    id: json['id'] as String? ?? '',
    contentId: json['contentId'] as String,
    contentType: TypeContenu.values.byName(json['contentType'] as String),
    userId: json['userId'] as String? ?? '',
    parentId: json['parentId'] as String?,
    auteur: json['pseudo'] as String? ?? '',
    initiales: json['initiales'] as String? ?? '',
    texte: json['texte'] as String? ?? '',
    createdAt: DateTime.parse(json['createdAt'] as String),
    likes: (json['likes'] as num?)?.toInt() ?? 0,
    likedByMe: json['likedByMe'] as bool? ?? false,
    nbReponses: (json['nbReponses'] as num?)?.toInt() ?? 0,
    enseignant: json['enseignant'] as bool? ?? false,
  );
}

enum TypeNotification { streak, nouveauContenu, resultat, commentaire, forfait }

TypeNotification _typeNotifDepuisString(String raw) {
  switch (raw) {
    case 'streak':
    case 'STREAK':
    case 'STREAK_REMINDER':
      return TypeNotification.streak;
    case 'nouveauContenu':
    case 'NEW_CONTENT_FROM_FOLLOWED_CREATOR':
      return TypeNotification.nouveauContenu;
    case 'resultat':
    case 'RESULTAT':
      return TypeNotification.resultat;
    case 'commentaire':
    case 'COMMENT_ON_CONTENT':
      return TypeNotification.commentaire;
    case 'forfait':
    case 'SUBSCRIPTION_EXPIRATION':
      return TypeNotification.forfait;
    default:
      return TypeNotification.nouveauContenu;
  }
}

class NotificationApp {
  final String id;
  final TypeNotification type;
  final String titre;
  final String detail;
  final DateTime createdAt;
  final bool lue;
  const NotificationApp({
    this.id = '',
    required this.type,
    required this.titre,
    required this.detail,
    required this.createdAt,
    this.lue = false,
  });

  String get ilYA {
    final duree = DateTime.now().difference(createdAt);
    if (duree.inMinutes < 1) return 'à l’instant';
    if (duree.inHours < 1) return '${duree.inMinutes} min';
    if (duree.inDays < 1) return '${duree.inHours} h';
    return '${duree.inDays} j';
  }

  factory NotificationApp.depuisJson(Map<String, dynamic> json) =>
      NotificationApp(
        id: json['id'] as String? ?? '',
        type: _typeNotifDepuisString(
          json['type'] as String? ?? 'nouveauContenu',
        ),
        titre: json['titre'] as String? ?? '',
        detail: json['detail'] as String? ?? '',
        createdAt: DateTime.parse(json['createdAt'] as String),
        lue: json['lue'] as bool? ?? json['isRead'] as bool? ?? false,
      );

  NotificationApp copier({bool? lue}) => NotificationApp(
    id: id,
    type: type,
    titre: titre,
    detail: detail,
    createdAt: createdAt,
    lue: lue ?? this.lue,
  );
}

// ─── Parsing factories (Phase 5) ────────────────────────────────────────

extension CreateurJson on Createur {
  static Createur depuisJson(Map<String, dynamic> json) => Createur(
    id: json['id'] as String? ?? '',
    pseudo: json['pseudo'] as String? ?? '',
    nom: json['nom'] as String? ?? '',
    etablissement: json['etablissement'] as String? ?? '',
    initiales: json['initiales'] as String? ?? '',
    abonnes: (json['abonnes'] as num?)?.toInt() ?? 0,
    contenus: (json['contenus'] as num?)?.toInt() ?? 0,
    bio: json['bio'] as String? ?? '',
  );

  Map<String, dynamic> enJson() => {
    'id': id,
    'pseudo': pseudo,
    'nom': nom,
    'etablissement': etablissement,
    'initiales': initiales,
    'abonnes': abonnes,
    'contenus': contenus,
    'bio': bio,
  };
}

extension ContenuResumeJson on ContenuResume {
  static ContenuResume depuisJson(
    Map<String, dynamic> json, {
    String? createurId,
  }) {
    final type = TypeContenu.values.byName(json['type'] as String);
    final langue = json['langue'] as String?;
    final typeLabel = switch (type) {
      TypeContenu.quiz => 'Quiz',
      TypeContenu.fiche => 'Fiche',
      TypeContenu.podcast => 'Podcast',
    };
    final dateBrute = json['createdAt'] ?? json['publieLe'];

    return ContenuResume(
      id: json['id'] as String? ?? '',
      type: type,
      titre: json['titre'] as String? ?? '',
      meta:
          json['meta'] as String? ??
          (langue == null ? typeLabel : '$typeLabel · ${langue.toUpperCase()}'),
      createurId:
          createurId ??
          json['createurId'] as String? ??
          (json['createur'] as Map?)?['id'] as String? ??
          '',
      createurPseudo:
          json['createurPseudo'] as String? ??
          (json['createur'] as Map?)?['pseudo'] as String? ??
          '',
      matiere: json['matiere'] as String? ?? '',
      publieLe: DateTime.parse(dateBrute as String),
      fait: json['fait'] as bool? ?? false,
      horsLigne: json['horsLigne'] as bool? ?? false,
      position: (json['position'] as num?)?.toInt() ?? 0,
      langueAudio: json['langueAudio'] as String?,
    );
  }

  Map<String, dynamic> enJson() => {
    'id': id,
    'type': type.name,
    'titre': titre,
    'meta': meta,
    'createurId': createurId,
    'createurPseudo': createurPseudo,
    'matiere': matiere,
    'publieLe': publieLe.toIso8601String(),
    'fait': fait,
    'horsLigne': horsLigne,
    'position': position,
    if (langueAudio != null) 'langueAudio': langueAudio,
  };
}
