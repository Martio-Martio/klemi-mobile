import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import '../Configuration/api_client.dart';
import '../Models/feed_item.dart';
import 'api_exception.dart';

enum TypeCreation { quiz, fiche, podcast }

sealed class SourceCreation {
  const SourceCreation();
}

class SourceFichier extends SourceCreation {
  final File fichier;
  const SourceFichier(this.fichier);
}

class SourceImages extends SourceCreation {
  final List<File> images;
  const SourceImages(this.images);
}

class SourceYoutube extends SourceCreation {
  final String url;
  const SourceYoutube(this.url);
}

class SourceTexte extends SourceCreation {
  final String texte;
  const SourceTexte(this.texte);
}

class OptionsCreation {
  final int nombreQuestions;
  final int nombreFlashcards;

  /// Accepte les libellés UI `court`/`moyen` et les valeurs API `COURT`/`LONG`.
  final String? dureePodcast;
  final String? titre;
  final String? description;

  const OptionsCreation({
    this.nombreQuestions = 10,
    this.nombreFlashcards = 10,
    this.dureePodcast,
    this.titre,
    this.description,
  });
}

class JobCreation {
  final String jobId;
  final TypeCreation type;
  final SourceCreation source;
  final String titre;
  final FeedItem? itemImmediat;

  const JobCreation({
    required this.jobId,
    required this.type,
    required this.source,
    required this.titre,
    this.itemImmediat,
  });
}

class StatutJob {
  final String etat;
  final int pourcentage;
  final String? message;
  final FeedItem? item;
  final String? contenuId;
  final String? erreur;

  const StatutJob({
    required this.etat,
    this.pourcentage = 0,
    this.message,
    this.item,
    this.contenuId,
    this.erreur,
  });

  bool get termine {
    final normalise = etat.toLowerCase();
    return normalise == 'completed' || normalise == 'done';
  }

  bool get echoue => etat.toLowerCase() == 'failed';
}

/// Wrapper des endpoints de génération et de leurs traitements asynchrones.
class CreationApi {
  final ApiClient _client;

  CreationApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  // ─── Quiz ──────────────────────────────────────────────────────────────

  Future<JobCreation> genererQuizDepuisFichier(
    SourceFichier source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.quiz, options);
    return _uploadFichierVersJob(
      path: '/files/upload',
      champFichier: 'file',
      fichier: source.fichier,
      champs: _champsQuiz(language, options, titre),
      type: TypeCreation.quiz,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> genererQuizDepuisImages(
    SourceImages source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.quiz, options);
    return _uploadImagesVersJob(
      path: '/files/upload-multiple-images',
      champFichier: 'file',
      images: source.images,
      champs: _champsQuiz(language, options, titre),
      type: TypeCreation.quiz,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> genererQuizDepuisYoutube(
    SourceYoutube source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.quiz, options);
    final reponse =
        await _client.post(
              '/files/youtube-qcm',
              body: {
                'youtubeUrl': source.url,
                'quizTitle': titre,
                'quizDescription': _description(options),
                'numberOfQuestions': options.nombreQuestions,
                'language': language,
              },
            )
            as Map<String, dynamic>;
    return _parserJob(reponse, TypeCreation.quiz, source, titre);
  }

  Future<JobCreation> genererQuizDepuisTexte(
    SourceTexte source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.quiz, options);
    return _uploadTexteVersJob(
      path: '/files/upload',
      texte: source.texte,
      champs: _champsQuiz(language, options, titre),
      type: TypeCreation.quiz,
      source: source,
      titre: titre,
    );
  }

  // ─── Fiche ─────────────────────────────────────────────────────────────

  Future<JobCreation> genererFicheDepuisFichier(
    SourceFichier source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.fiche, options);
    return _uploadFichierVersJob(
      path: '/fiches-revision-files/upload',
      champFichier: 'file',
      fichier: source.fichier,
      champs: _champsFiche(language, options, titre),
      type: TypeCreation.fiche,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> genererFicheDepuisImages(
    SourceImages source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.fiche, options);
    return _uploadImagesVersJob(
      path: '/revision-images/upload',
      champFichier: 'files',
      images: source.images,
      champs: {
        'language': language,
        'title': titre,
        'description': _description(options),
      },
      type: TypeCreation.fiche,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> genererFicheDepuisYoutube(
    SourceYoutube source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.fiche, options);
    final reponse =
        await _client.post(
              '/youtube-fiche-revision',
              body: {
                'youtubeUrl': source.url,
                'titre': titre,
                'description': _description(options),
                'nombreFlashcards': options.nombreFlashcards,
                'language': language,
              },
            )
            as Map<String, dynamic>;
    return _parserJob(reponse, TypeCreation.fiche, source, titre);
  }

  Future<JobCreation> genererFicheDepuisTexte(
    SourceTexte source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.fiche, options);
    return _uploadTexteVersJob(
      path: '/fiches-revision-files/upload',
      texte: source.texte,
      champs: _champsFiche(language, options, titre),
      type: TypeCreation.fiche,
      source: source,
      titre: titre,
    );
  }

  // ─── Podcast ───────────────────────────────────────────────────────────

  Future<JobCreation> genererPodcast(
    SourceCreation source, {
    required String language,
    required OptionsCreation options,
  }) async {
    final titre = _titre(TypeCreation.podcast, options);
    final champs = {
      'langue': language,
      'longueur': _longueurPodcast(options.dureePodcast),
      'titre': titre,
      'visibility': 'PRIVATE',
    };

    switch (source) {
      case SourceFichier(:final fichier):
        return _uploadFichierVersJob(
          path: '/podcasts/upload',
          champFichier: 'file',
          fichier: fichier,
          champs: champs,
          type: TypeCreation.podcast,
          source: source,
          titre: titre,
        );
      case SourceTexte(:final texte):
        final reponse =
            await _client.post(
                  '/podcasts',
                  body: {...champs, 'sourceType': 'TEXT', 'sourceRef': texte},
                )
                as Map<String, dynamic>;
        return _parserJob(reponse, TypeCreation.podcast, source, titre);
      case SourceYoutube(:final url):
        final reponse =
            await _client.post(
                  '/podcasts',
                  body: {...champs, 'sourceType': 'YOUTUBE', 'sourceRef': url},
                )
                as Map<String, dynamic>;
        return _parserJob(reponse, TypeCreation.podcast, source, titre);
      case SourceImages():
        throw ApiException(
          statusCode: 400,
          message:
              'Les podcasts ne peuvent pas être générés depuis des photos. '
              'Utilise plutôt un fichier, un lien YouTube ou du texte.',
          code: 'PODCAST_IMAGES_NON_SUPPORTE',
        );
    }
  }

  // ─── Suivi des traitements ─────────────────────────────────────────────

  Future<StatutJob> statutJob(JobCreation job) async {
    final Map<String, dynamic> reponse;
    switch (job.type) {
      case TypeCreation.podcast:
        reponse =
            await _client.get('/podcasts/${job.jobId}') as Map<String, dynamic>;
      case TypeCreation.quiz:
        reponse = switch (job.source) {
          SourceYoutube() =>
            await _client.get('/files/youtube-qcm/job-status/${job.jobId}')
                as Map<String, dynamic>,
          _ =>
            await _client.get('/files/job-status', query: {'jobId': job.jobId})
                as Map<String, dynamic>,
        };
      case TypeCreation.fiche:
        reponse = switch (job.source) {
          SourceYoutube() =>
            await _client.get('/youtube-fiche-revision/job-status/${job.jobId}')
                as Map<String, dynamic>,
          SourceImages() =>
            await _client.get('/revision-images/job/${job.jobId}')
                as Map<String, dynamic>,
          _ =>
            await _client.get(
                  '/fiches-revision-files/job-status',
                  query: {'jobId': job.jobId},
                )
                as Map<String, dynamic>,
        };
    }

    final etat =
        (reponse['status'] ??
                reponse['state'] ??
                reponse['statut'] ??
                'pending')
            .toString();
    final resultat = reponse['result'] is Map<String, dynamic>
        ? reponse['result'] as Map<String, dynamic>
        : null;
    final termine =
        etat.toLowerCase() == 'completed' || etat.toLowerCase() == 'done';
    var contenuId = job.type == TypeCreation.podcast
        ? job.jobId
        : _idContenu(resultat, job.type);
    if (termine && contenuId == null && job.type == TypeCreation.fiche) {
      contenuId = await _retrouverIdFiche(job.titre);
    }

    return StatutJob(
      etat: etat,
      pourcentage:
          (reponse['progress'] as num?)?.toInt() ??
          (job.type == TypeCreation.podcast && termine ? 100 : 0),
      message: (reponse['message'] ?? reponse['step']) as String?,
      item: reponse['item'] is Map<String, dynamic>
          ? feedItemDepuisJson(reponse['item'] as Map<String, dynamic>)
          : null,
      contenuId: contenuId,
      erreur:
          (reponse['error'] ??
                  reponse['failedReason'] ??
                  reponse['errorMessage'])
              as String?,
    );
  }

  // ─── Helpers privés ────────────────────────────────────────────────────

  Map<String, String> _champsQuiz(
    String language,
    OptionsCreation options,
    String titre,
  ) => {
    'language': language,
    'quizTitle': titre,
    'quizDescription': _description(options),
    'numberOfQuestions': options.nombreQuestions.toString(),
  };

  Map<String, String> _champsFiche(
    String language,
    OptionsCreation options,
    String titre,
  ) => {
    'language': language,
    'ficheTitle': titre,
    'ficheDescription': _description(options),
    'numberOfFlashcards': options.nombreFlashcards.toString(),
  };

  String _titre(TypeCreation type, OptionsCreation options) {
    final titre = options.titre?.trim();
    if (titre != null && titre.isNotEmpty) return titre;
    final label = switch (type) {
      TypeCreation.quiz => 'Quiz mobile',
      TypeCreation.fiche => 'Fiche mobile',
      TypeCreation.podcast => 'Podcast mobile',
    };
    return '$label ${DateTime.now().toUtc().toIso8601String()}';
  }

  String _description(OptionsCreation options) {
    final description = options.description?.trim();
    return description == null || description.isEmpty
        ? 'Contenu créé depuis Klemi Mobile'
        : description;
  }

  String _longueurPodcast(String? valeur) => switch (valeur?.toLowerCase()) {
    'long' || 'moyen' => 'LONG',
    _ => 'COURT',
  };

  Future<JobCreation> _uploadTexteVersJob({
    required String path,
    required String texte,
    required Map<String, String> champs,
    required TypeCreation type,
    required SourceCreation source,
    required String titre,
  }) async {
    final fichier = http.MultipartFile.fromString(
      'file',
      texte,
      filename: 'cours.txt',
      contentType: MediaType('text', 'plain'),
    );
    return _envoyerMultipart(
      path: path,
      champs: champs,
      fichiers: [fichier],
      type: type,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> _uploadFichierVersJob({
    required String path,
    required String champFichier,
    required File fichier,
    required Map<String, String> champs,
    required TypeCreation type,
    required SourceCreation source,
    required String titre,
  }) async {
    final multipartFile = await http.MultipartFile.fromPath(
      champFichier,
      fichier.path,
      contentType: _mediaType(fichier.path),
    );
    return _envoyerMultipart(
      path: path,
      champs: champs,
      fichiers: [multipartFile],
      type: type,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> _uploadImagesVersJob({
    required String path,
    required String champFichier,
    required List<File> images,
    required Map<String, String> champs,
    required TypeCreation type,
    required SourceCreation source,
    required String titre,
  }) async {
    final fichiers = <http.MultipartFile>[];
    for (final image in images) {
      fichiers.add(
        await http.MultipartFile.fromPath(
          champFichier,
          image.path,
          contentType: _mediaType(image.path),
        ),
      );
    }
    return _envoyerMultipart(
      path: path,
      champs: champs,
      fichiers: fichiers,
      type: type,
      source: source,
      titre: titre,
    );
  }

  Future<JobCreation> _envoyerMultipart({
    required String path,
    required Map<String, String> champs,
    required List<http.MultipartFile> fichiers,
    required TypeCreation type,
    required SourceCreation source,
    required String titre,
  }) async {
    final reponse =
        await _client.multipart(path, champs: champs, fichiers: fichiers)
            as Map<String, dynamic>;
    return _parserJob(reponse, type, source, titre);
  }

  MediaType? _mediaType(String chemin) {
    final mime = lookupMimeType(chemin);
    if (mime == null) return null;
    final parties = mime.split('/');
    return parties.length == 2 ? MediaType(parties[0], parties[1]) : null;
  }

  JobCreation _parserJob(
    Map<String, dynamic> reponse,
    TypeCreation type,
    SourceCreation source,
    String titre,
  ) {
    final ids = reponse['jobIds'];
    final jobId =
        (reponse['jobId'] ??
                reponse['id'] ??
                (ids is List && ids.isNotEmpty ? ids.first : ''))
            .toString();
    final itemBrut = reponse['item'];
    return JobCreation(
      jobId: jobId,
      type: type,
      source: source,
      titre: titre,
      itemImmediat: itemBrut is Map<String, dynamic>
          ? feedItemDepuisJson(itemBrut)
          : null,
    );
  }

  String? _idContenu(Map<String, dynamic>? resultat, TypeCreation type) {
    if (resultat == null) return null;
    final direct =
        resultat['resultId'] ??
        resultat['ficheRevisionId'] ??
        resultat['ficheId'];
    if (direct != null) return direct.toString();
    final cle = type == TypeCreation.quiz ? 'quiz' : 'ficheDeRevision';
    final contenu = resultat[cle];
    return contenu is Map<String, dynamic> ? contenu['id']?.toString() : null;
  }

  Future<String?> _retrouverIdFiche(String titre) async {
    final reponse = await _client.get(
      '/fiches-de-revision/user/me',
      query: {
        'page': 1,
        'limit': 100,
        'sortBy': 'createdAt',
        'sortOrder': 'DESC',
      },
    );
    final List<dynamic> fiches;
    if (reponse is List) {
      fiches = reponse;
    } else if (reponse is Map<String, dynamic>) {
      final items = reponse['items'] ?? reponse['data'];
      fiches = items is List ? items : const [];
    } else {
      return null;
    }
    for (final fiche in fiches) {
      if (fiche is Map<String, dynamic> && fiche['titre'] == titre) {
        return fiche['id']?.toString();
      }
    }
    return null;
  }
}
