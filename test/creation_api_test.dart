import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Services/api_exception.dart';
import 'package:klemi/Services/creation_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ApiClient clientAvecReponse(
    http.Response Function(http.BaseRequest req) handler, {
    String? langue,
    String? langueAudio,
  }) {
    final mock = MockClient((req) async => handler(req));
    return ApiClient(
      baseUrl: 'https://exemple.test/api',
      resoudreLangue: () => langue ?? 'fr',
      resoudreLangueAudio: langueAudio == null ? null : () => langueAudio,
      resoudreToken: () async => 'tok',
      client: mock,
    );
  }

  File fichierTemporaire(String nom, String contenu) {
    final dir = Directory.systemTemp.createTempSync('klemi_api_upload_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    return File('${dir.path}/$nom')..writeAsStringSync(contenu);
  }

  void verifierChamp(http.Request requete, String nom, String valeur) {
    final corps = utf8.decode(requete.bodyBytes);
    final champ = RegExp(
      'name="${RegExp.escape(nom)}"[\\s\\S]*?\\r\\n\\r\\n${RegExp.escape(valeur)}\\r\\n',
    );
    expect(corps, contains(champ));
  }

  group('CreationApi — quiz', () {
    test('fichier utilise les champs quizTitle et quizDescription', () async {
      final document = fichierTemporaire('cours.pdf', 'contenu-pdf');
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'q-file'}), 201);
        }),
      );

      final job = await api.genererQuizDepuisFichier(
        SourceFichier(document),
        language: 'fr',
        options: const OptionsCreation(
          nombreQuestions: 20,
          titre: 'Révolution romaine',
          description: 'Quiz du chapitre 3',
        ),
      );

      expect(req.url.path, '/api/files/upload');
      final corps = utf8.decode(req.bodyBytes);
      verifierChamp(req, 'language', 'fr');
      verifierChamp(req, 'quizTitle', 'Révolution romaine');
      verifierChamp(req, 'quizDescription', 'Quiz du chapitre 3');
      verifierChamp(req, 'numberOfQuestions', '20');
      expect(corps, isNot(contains('name="type"')));
      expect(corps, contains('name="file"; filename="cours.pdf"'));
      expect(job.jobId, 'q-file');
      expect(job.type, TypeCreation.quiz);
    });

    test('texte est transmis comme fichier TXT à /files/upload', () async {
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'q-texte'}), 201);
        }),
      );

      await api.genererQuizDepuisTexte(
        const SourceTexte('Histoire du Mali'),
        language: 'fr',
        options: const OptionsCreation(titre: 'Histoire du Mali'),
      );

      expect(req.url.path, '/api/files/upload');
      expect(req.headers['content-type'], contains('multipart/form-data'));
      final corps = utf8.decode(req.bodyBytes);
      verifierChamp(req, 'quizTitle', 'Histoire du Mali');
      expect(corps, contains('name="file"; filename="cours.txt"'));
      expect(corps.toLowerCase(), contains('content-type: text/plain'));
      expect(corps, contains('Histoire du Mali'));
    });

    test(
      'images utilisent les champs quiz et exposent le premier jobId',
      () async {
        final images = [
          fichierTemporaire('page1.png', 'image-1'),
          fichierTemporaire('page2.png', 'image-2'),
        ];
        late http.Request req;
        final api = CreationApi(
          clientAvecReponse((r) {
            req = r as http.Request;
            return http.Response(
              jsonEncode({
                'jobIds': ['q-images'],
              }),
              201,
            );
          }),
        );

        final job = await api.genererQuizDepuisImages(
          SourceImages(images),
          language: 'fr',
          options: const OptionsCreation(
            titre: 'Quiz photos',
            description: 'Pages du cours',
          ),
        );

        expect(req.url.path, '/api/files/upload-multiple-images');
        final corps = utf8.decode(req.bodyBytes);
        verifierChamp(req, 'quizTitle', 'Quiz photos');
        verifierChamp(req, 'quizDescription', 'Pages du cours');
        expect(
          corps.indexOf('filename="page1.png"'),
          lessThan(corps.indexOf('filename="page2.png"')),
        );
        expect(job.jobId, 'q-images');
      },
    );

    test('YouTube envoie youtubeUrl et les métadonnées du quiz', () async {
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'q-youtube'}), 201);
        }),
      );

      final job = await api.genererQuizDepuisYoutube(
        const SourceYoutube('https://youtu.be/dQw4w9WgXcQ'),
        language: 'fr',
        options: const OptionsCreation(
          nombreQuestions: 15,
          titre: 'Quiz vidéo',
          description: 'Description vidéo',
        ),
      );

      expect(req.url.path, '/api/files/youtube-qcm');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['youtubeUrl'], 'https://youtu.be/dQw4w9WgXcQ');
      expect(body['quizTitle'], 'Quiz vidéo');
      expect(body['quizDescription'], 'Description vidéo');
      expect(body['numberOfQuestions'], 15);
      expect(body['language'], 'fr');
      expect(body, isNot(contains('url')));
      expect(job.source, isA<SourceYoutube>());
    });
  });

  group('CreationApi — fiche', () {
    test('fichier utilise ficheTitle et numberOfFlashcards', () async {
      final document = fichierTemporaire('cours.docx', 'contenu-docx');
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'f-file'}), 201);
        }),
      );

      final job = await api.genererFicheDepuisFichier(
        SourceFichier(document),
        language: 'en',
        options: const OptionsCreation(
          titre: 'Fiche unique',
          description: 'Description fiche',
          nombreFlashcards: 12,
        ),
      );

      expect(req.url.path, '/api/fiches-revision-files/upload');
      final corps = utf8.decode(req.bodyBytes);
      verifierChamp(req, 'language', 'en');
      verifierChamp(req, 'ficheTitle', 'Fiche unique');
      verifierChamp(req, 'ficheDescription', 'Description fiche');
      verifierChamp(req, 'numberOfFlashcards', '12');
      expect(corps, isNot(contains('name="type"')));
      expect(job.titre, 'Fiche unique');
    });

    test(
      'texte est transmis comme fichier TXT à /fiches-revision-files/upload',
      () async {
        late http.Request req;
        final api = CreationApi(
          clientAvecReponse((r) {
            req = r as http.Request;
            return http.Response(jsonEncode({'jobId': 'f-texte'}), 201);
          }),
        );

        await api.genererFicheDepuisTexte(
          const SourceTexte('La révolution de 1791'),
          language: 'fr',
          options: const OptionsCreation(titre: 'Révolution de 1791'),
        );

        expect(req.url.path, '/api/fiches-revision-files/upload');
        final corps = utf8.decode(req.bodyBytes);
        verifierChamp(req, 'ficheTitle', 'Révolution de 1791');
        expect(corps, contains('name="file"; filename="cours.txt"'));
        expect(corps, contains('La révolution de 1791'));
      },
    );

    test('images utilisent le champ files, title et description', () async {
      final images = [
        fichierTemporaire('page1.jpg', 'image-1'),
        fichierTemporaire('page2.jpg', 'image-2'),
      ];
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'f-images'}), 201);
        }),
      );

      await api.genererFicheDepuisImages(
        SourceImages(images),
        language: 'fr',
        options: const OptionsCreation(
          titre: 'Fiche photos',
          description: 'Description photos',
        ),
      );

      expect(req.url.path, '/api/revision-images/upload');
      final corps = utf8.decode(req.bodyBytes);
      expect(corps, contains('name="files"; filename="page1.jpg"'));
      expect(corps, contains('name="files"; filename="page2.jpg"'));
      verifierChamp(req, 'title', 'Fiche photos');
      verifierChamp(req, 'description', 'Description photos');
      expect(corps, isNot(contains('name="type"')));
    });

    test('YouTube envoie youtubeUrl, titre et nombreFlashcards', () async {
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(jsonEncode({'jobId': 'f-youtube'}), 201);
        }),
      );

      await api.genererFicheDepuisYoutube(
        const SourceYoutube('https://youtu.be/dQw4w9WgXcQ'),
        language: 'fr',
        options: const OptionsCreation(
          titre: 'Fiche vidéo',
          description: 'Description vidéo',
          nombreFlashcards: 8,
        ),
      );

      expect(req.url.path, '/api/youtube-fiche-revision');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['youtubeUrl'], 'https://youtu.be/dQw4w9WgXcQ');
      expect(body['titre'], 'Fiche vidéo');
      expect(body['description'], 'Description vidéo');
      expect(body['nombreFlashcards'], 8);
      expect(body['language'], 'fr');
    });
  });

  group('CreationApi — podcast', () {
    test('fichier utilise /podcasts/upload et les champs du contrat', () async {
      final document = fichierTemporaire('cours.pdf', 'contenu-podcast');
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(
            jsonEncode({'id': 'p-file', 'statut': 'PENDING'}),
            201,
          );
        }),
      );

      final job = await api.genererPodcast(
        SourceFichier(document),
        language: 'bm',
        options: const OptionsCreation(
          dureePodcast: 'court',
          titre: 'Podcast Soundiata',
        ),
      );

      expect(req.url.path, '/api/podcasts/upload');
      final corps = utf8.decode(req.bodyBytes);
      verifierChamp(req, 'langue', 'bm');
      verifierChamp(req, 'longueur', 'COURT');
      verifierChamp(req, 'titre', 'Podcast Soundiata');
      verifierChamp(req, 'visibility', 'PRIVATE');
      expect(corps, isNot(contains('name="source"')));
      expect(job.jobId, 'p-file');
      expect(job.type, TypeCreation.podcast);
    });

    test('texte envoie sourceType TEXT, sourceRef et longueur LONG', () async {
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse(
          (r) {
            req = r as http.Request;
            return http.Response(
              jsonEncode({'id': 'p-texte', 'statut': 'PENDING'}),
              201,
            );
          },
          langue: 'fr',
          langueAudio: 'bm',
        ),
      );

      await api.genererPodcast(
        const SourceTexte('Soundiata Keita'),
        language: 'bm',
        options: const OptionsCreation(
          dureePodcast: 'moyen',
          titre: 'Épopée mandingue',
        ),
      );

      expect(req.url.path, '/api/podcasts');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['langue'], 'bm');
      expect(body['sourceType'], 'TEXT');
      expect(body['sourceRef'], 'Soundiata Keita');
      expect(body['longueur'], 'LONG');
      expect(body['visibility'], 'PRIVATE');
      expect(req.headers['x-language-audio'], 'bm');
    });

    test('YouTube envoie sourceType YOUTUBE et sourceRef', () async {
      late http.Request req;
      final api = CreationApi(
        clientAvecReponse((r) {
          req = r as http.Request;
          return http.Response(
            jsonEncode({'id': 'p-youtube', 'statut': 'PENDING'}),
            201,
          );
        }),
      );

      await api.genererPodcast(
        const SourceYoutube('https://youtu.be/dQw4w9WgXcQ'),
        language: 'fr',
        options: const OptionsCreation(titre: 'Podcast vidéo'),
      );

      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['sourceType'], 'YOUTUBE');
      expect(body['sourceRef'], 'https://youtu.be/dQw4w9WgXcQ');
      expect(body['longueur'], 'COURT');
    });

    test('images restent refusées localement', () async {
      final api = CreationApi(
        clientAvecReponse((_) => http.Response('{}', 200)),
      );
      await expectLater(
        () => api.genererPodcast(
          SourceImages(const []),
          language: 'bm',
          options: const OptionsCreation(),
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'PODCAST_IMAGES_NON_SUPPORTE',
          ),
        ),
      );
    });
  });

  group('CreationApi — suivi des traitements', () {
    test('quiz completed à 75 % expose result.quiz.id', () async {
      final api = CreationApi(
        clientAvecReponse((r) {
          expect(r.url.path, '/api/files/job-status');
          expect(r.url.queryParameters['jobId'], 'q-1');
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'progress': 75,
              'result': {
                'success': true,
                'quiz': {'id': 'quiz-cree'},
              },
            }),
            200,
          );
        }),
      );

      final statut = await api.statutJob(
        const JobCreation(
          jobId: 'q-1',
          type: TypeCreation.quiz,
          source: SourceTexte('cours'),
          titre: 'Quiz',
        ),
      );

      expect(statut.termine, isTrue);
      expect(statut.pourcentage, 75);
      expect(statut.contenuId, 'quiz-cree');
    });

    test(
      'fiche fichier terminée sans résultat est retrouvée par son titre',
      () async {
        var appel = 0;
        final api = CreationApi(
          clientAvecReponse((r) {
            appel++;
            if (appel == 1) {
              expect(r.url.path, '/api/fiches-revision-files/job-status');
              expect(r.url.queryParameters['jobId'], 'f-1');
              return http.Response(
                jsonEncode({
                  'state': 'completed',
                  'progress': 75,
                  'result': null,
                }),
                200,
              );
            }
            expect(r.url.path, '/api/fiches-de-revision/user/me');
            expect(r.url.queryParameters['limit'], '100');
            return http.Response(
              jsonEncode({
                'items': [
                  {'id': 'ancienne-fiche', 'titre': 'Autre'},
                  {'id': 'fiche-creee', 'titre': 'Fiche unique'},
                ],
              }),
              200,
            );
          }),
        );

        final statut = await api.statutJob(
          const JobCreation(
            jobId: 'f-1',
            type: TypeCreation.fiche,
            source: SourceTexte('cours'),
            titre: 'Fiche unique',
          ),
        );

        expect(statut.termine, isTrue);
        expect(statut.contenuId, 'fiche-creee');
        expect(appel, 2);
      },
    );

    test(
      'fiche images suit /revision-images/job et lit ficheRevisionId',
      () async {
        final api = CreationApi(
          clientAvecReponse((r) {
            expect(r.url.path, '/api/revision-images/job/f-images');
            return http.Response(
              jsonEncode({
                'status': 'completed',
                'progress': 100,
                'result': {'ficheRevisionId': 'fiche-images'},
              }),
              200,
            );
          }),
        );

        final statut = await api.statutJob(
          JobCreation(
            jobId: 'f-images',
            type: TypeCreation.fiche,
            source: SourceImages([fichierTemporaire('cours.jpg', 'image')]),
            titre: 'Fiche',
          ),
        );

        expect(statut.contenuId, 'fiche-images');
      },
    );

    test(
      'podcast COMPLETED est terminal sans exiger un item du feed public',
      () async {
        final api = CreationApi(
          clientAvecReponse((r) {
            expect(r.url.path, '/api/podcasts/p-1');
            return http.Response(
              jsonEncode({
                'id': 'p-1',
                'statut': 'COMPLETED',
                'audioUrl': 'https://exemple.test/audio.mp3',
              }),
              200,
            );
          }),
        );

        final statut = await api.statutJob(
          const JobCreation(
            jobId: 'p-1',
            type: TypeCreation.podcast,
            source: SourceTexte('cours'),
            titre: 'Podcast',
          ),
        );

        expect(statut.etat, 'COMPLETED');
        expect(statut.termine, isTrue);
        expect(statut.contenuId, 'p-1');
        expect(statut.item, isNull);
      },
    );

    for (final cas in [('PENDING', 0), ('SCRIPT', 30), ('AUDIO', 70)]) {
      test('podcast ${cas.$1} expose une progression parlante', () async {
        final api = CreationApi(
          clientAvecReponse(
            (_) => http.Response(jsonEncode({'statut': cas.$1}), 200),
          ),
        );

        final statut = await api.statutJob(
          const ReferenceJob(
            jobId: 'p-1',
            type: TypeCreation.podcast,
            sourceType: TypeSourceCreation.fichier,
            titre: 'Podcast',
          ),
        );

        expect(statut.pourcentage, cas.$2);
        expect(statut.actif, isTrue);
      });
    }

    test('quiz YouTube utilise sa route de suivi dédiée', () async {
      final api = CreationApi(
        clientAvecReponse((r) {
          expect(r.url.path, '/api/files/youtube-qcm/job-status/q-youtube');
          return http.Response(
            jsonEncode({'status': 'active', 'progress': 40}),
            200,
          );
        }),
      );

      final statut = await api.statutJob(
        const JobCreation(
          jobId: 'q-youtube',
          type: TypeCreation.quiz,
          source: SourceYoutube('https://youtu.be/dQw4w9WgXcQ'),
          titre: 'Quiz',
        ),
      );

      expect(statut.etat, 'active');
      expect(statut.termine, isFalse);
    });

    test(
      'une fiche images restaurée suit sa route sans reconstruire de fichier',
      () async {
        final api = CreationApi(
          clientAvecReponse((r) {
            expect(r.url.path, '/api/revision-images/job/f-restauree');
            return http.Response(
              jsonEncode({
                'status': 'DONE',
                'progress': 120,
                'result': {'ficheRevisionId': 'fiche-restauree'},
              }),
              200,
            );
          }),
        );

        final statut = await api.statutJob(
          const ReferenceJob(
            jobId: 'f-restauree',
            type: TypeCreation.fiche,
            sourceType: TypeSourceCreation.images,
            titre: 'Fiche restaurée',
          ),
        );

        expect(statut.termine, isTrue);
        expect(statut.pourcentage, 100);
      },
    );

    test(
      'une réponse sans état est refusée au lieu de simuler pending',
      () async {
        final api = CreationApi(
          clientAvecReponse(
            (_) => http.Response(jsonEncode({'progress': 20}), 200),
          ),
        );

        await expectLater(
          () => api.statutJob(
            const ReferenceJob(
              jobId: 'q-invalide',
              type: TypeCreation.quiz,
              sourceType: TypeSourceCreation.texte,
              titre: 'Quiz',
            ),
          ),
          throwsA(isA<FormatException>()),
        );
      },
    );
  });

  group('CreationApi — erreurs backend', () {
    test('400 UNSUPPORTED_LANGUAGE conserve le code et le message', () async {
      final api = CreationApi(
        clientAvecReponse(
          (_) => http.Response(
            jsonEncode({
              'statusCode': 400,
              'code': 'UNSUPPORTED_LANGUAGE',
              'message': 'Langue bm non supportée pour les quiz.',
            }),
            400,
          ),
        ),
      );

      await expectLater(
        () => api.genererQuizDepuisTexte(
          const SourceTexte('x'),
          language: 'bm',
          options: const OptionsCreation(),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.code, 'code', 'UNSUPPORTED_LANGUAGE')
              .having((e) => e.message, 'message', contains('bm')),
        ),
      );
    });

    test('402 QUOTA_DEPASSE est propagé', () async {
      final api = CreationApi(
        clientAvecReponse(
          (_) => http.Response(
            jsonEncode({
              'statusCode': 402,
              'code': 'QUOTA_DEPASSE',
              'message': 'Quota atteint.',
            }),
            402,
          ),
        ),
      );

      await expectLater(
        () => api.genererFicheDepuisTexte(
          const SourceTexte('x'),
          language: 'fr',
          options: const OptionsCreation(),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 402)
              .having((e) => e.code, 'code', 'QUOTA_DEPASSE'),
        ),
      );
    });
  });
}
