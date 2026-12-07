import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Pages/Feed/carte_fiche.dart';
import 'package:klemi/Pages/Feed/carte_podcast.dart';
import 'package:klemi/Pages/Feed/carte_quiz.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/feed_repository.dart';

FicheItem get _fiche =>
    feedItemDepuisJson({
          'id': 'f-1',
          'type': 'fiche',
          'titre': 'La révolution française',
          'langue': 'fr',
          'auteur': {
            'id': 'c-1',
            'pseudo': '@prof',
            'etablissement': 'Lycée',
            'initiales': 'PK',
          },
          'legende': 'Histoire',
          'sousTitre': '1789-1799',
          'essentiel': ['Chute de la Bastille'],
          'leSaviezVous': 'Un fait.',
          'dates': [
            {'annee': '1789', 'evenement': 'Prise de la Bastille'},
          ],
          'lexique': [
            {
              'mot': 'Sans-culottes',
              'definition': 'Révolutionnaires',
              'traduction': 'Traduction',
            },
          ],
        })
        as FicheItem;

QuizItem get _quiz =>
    feedItemDepuisJson({
          'id': 'q-1',
          'type': 'quiz',
          'titre': 'Question',
          'langue': 'fr',
          'auteur': {
            'id': 'c-1',
            'pseudo': '@prof',
            'etablissement': 'Lycée',
            'initiales': 'PK',
          },
          'legende': 'Géographie',
          'likes': 12,
          'matiere': 'Géographie',
          'numero': 1,
          'total': 1,
          'reponses': ['Paris', 'Lyon'],
          'bonneReponse': 0,
          'explication': 'Explication.',
        })
        as QuizItem;

PodcastItem get _podcast =>
    feedItemDepuisJson({
          'id': 'p-1',
          'type': 'podcast',
          'titre': 'Soundiata Keita',
          'langue': 'bm',
          'auteur': {
            'id': 'c-1',
            'pseudo': 'Klemi IA',
            'etablissement': 'Mandé',
            'initiales': 'K',
          },
          'legende': 'Épopée mandingue',
          'nomLangue': 'bamanankan',
          'voix': ['Fanta'],
          'transcript': [
            {'voix': 'Fanta', 'texte': 'I ni cɛ.', 'debutMs': 0},
          ],
          'dureeSec': 60,
        })
        as PodcastItem;

Widget _envelopper(Widget enfant) => ChangeNotifierProvider.value(
  value: AppState(),
  child: MaterialApp(
    theme: AppTheme.theme(),
    home: Scaffold(body: enfant),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  ajouterTests();
}

Future<void> _configurerTaille(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(402, 874));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void _brancherApi(http.Response Function(http.BaseRequest) handler) {
  ApiClient.brancher(
    ApiClient(
      baseUrl: 'https://exemple.test/api',
      resoudreLangue: () => 'fr',
      resoudreToken: () async => 'tok',
      client: MockClient((requete) async => handler(requete)),
    ),
  );
}

void ajouterTests() {
  testWidgets('Les commentaires d’une fiche utilisent son type et son ID', (
    tester,
  ) async {
    await _configurerTaille(tester);
    final appels = <String>[];
    _brancherApi((requete) {
      appels.add('${requete.method} ${requete.url.path}');
      if (requete.method == 'POST') {
        return http.Response(
          jsonEncode({
            'id': 'c-new',
            'contentType': 'fiche',
            'contentId': 'f-1',
            'userId': 'u-1',
            'pseudo': 'Moi',
            'initiales': 'M',
            'texte': 'Merci',
            'createdAt': '2026-12-06T12:00:00Z',
          }),
          201,
        );
      }
      return http.Response(
        jsonEncode({
          'items': [
            {
              'id': 'c1',
              'contentType': 'fiche',
              'contentId': 'f-1',
              'userId': 'u-2',
              'pseudo': 'A',
              'initiales': 'A',
              'texte': 'Bravo',
              'createdAt': '2026-12-06T11:00:00Z',
            },
          ],
          'total': 7,
        }),
        200,
      );
    });

    await tester.pumpWidget(
      _envelopper(CarteFiche(fiche: _fiche, prochain: 'Podcast')),
    );
    await tester.tap(find.text('Avis'));
    await tester.pumpAndSettle();

    expect(find.text('7 commentaires'), findsOneWidget);
    expect(find.text('Bravo'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Merci');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();

    expect(find.text('Merci'), findsOneWidget);
    expect(appels, [
      'GET /api/mobile/content/fiche/f-1/comments',
      'POST /api/mobile/content/fiche/f-1/comments',
    ]);
  });

  testWidgets('Les commentaires d’un podcast utilisent son type et son ID', (
    tester,
  ) async {
    await _configurerTaille(tester);
    final chemins = <String>[];
    _brancherApi((requete) {
      chemins.add(requete.url.path);
      return http.Response(jsonEncode({'items': [], 'total': 0}), 200);
    });

    await tester.pumpWidget(
      _envelopper(CartePodcast(podcast: _podcast, prochain: 'Quiz suivant')),
    );
    await tester.tap(find.text('Avis'));
    await tester.pumpAndSettle();

    expect(chemins, ['/api/mobile/content/podcast/p-1/comments']);
    expect(find.text('Sois le premier à commenter.'), findsOneWidget);
  });

  testWidgets('Le like du quiz utilise la route du feed', (tester) async {
    await _configurerTaille(tester);
    final appels = <String>[];
    _brancherApi((requete) {
      appels.add('${requete.method} ${requete.url.path}');
      return http.Response(jsonEncode({'liked': true, 'likes': 13}), 201);
    });

    await tester.pumpWidget(
      _envelopper(CarteQuiz(quiz: _quiz, prochain: 'Fiche', onSuivant: () {})),
    );
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();

    expect(appels, ['POST /api/mobile/feed/q-1/like']);
    expect(find.text('13'), findsOneWidget);
  });

  testWidgets('La fiche permet de liker et de garder le contenu', (
    tester,
  ) async {
    await _configurerTaille(tester);
    final appels = <String>[];
    _brancherApi((requete) {
      appels.add('${requete.method} ${requete.url.path}');
      return http.Response(
        jsonEncode(
          requete.url.path.endsWith('/like')
              ? {'liked': true, 'likes': 1}
              : {'saved': true, 'contentType': 'fiche'},
        ),
        201,
      );
    });

    await tester.pumpWidget(
      _envelopper(CarteFiche(fiche: _fiche, prochain: 'Podcast')),
    );
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();

    expect(appels, [
      'POST /api/mobile/feed/f-1/like',
      'POST /api/mobile/feed/f-1/save',
    ]);
    expect(find.text('1'), findsWidgets);
    expect(find.text('Fiche ajoutée à ta bibliothèque.'), findsOneWidget);
  });

  testWidgets('Le podcast permet de liker et de garder le contenu', (
    tester,
  ) async {
    await _configurerTaille(tester);
    final appels = <String>[];
    _brancherApi((requete) {
      appels.add('${requete.method} ${requete.url.path}');
      return http.Response(
        jsonEncode(
          requete.url.path.endsWith('/like')
              ? {'liked': true, 'likes': 1}
              : {'saved': true, 'contentType': 'podcast'},
        ),
        201,
      );
    });

    await tester.pumpWidget(
      _envelopper(CartePodcast(podcast: _podcast, prochain: 'Quiz')),
    );
    await tester.tap(find.text('0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();

    expect(appels, [
      'POST /api/mobile/feed/p-1/like',
      'POST /api/mobile/feed/p-1/save',
    ]);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Podcast ajouté à ta bibliothèque.'), findsOneWidget);
  });

  testWidgets('Fiche complète ouvre tous les contenus de la fiche', (
    tester,
  ) async {
    await _configurerTaille(tester);
    _brancherApi((_) => http.Response('{}', 200));

    await tester.pumpWidget(
      _envelopper(CarteFiche(fiche: _fiche, prochain: 'Podcast')),
    );
    await tester.tap(find.text('Fiche complète'));
    await tester.pumpAndSettle();

    expect(find.text('Toutes les dates clés'), findsOneWidget);
    expect(find.text('Prise de la Bastille'), findsOneWidget);
    expect(find.text('Sans-culottes'), findsOneWidget);
  });

  testWidgets('Un podcast sans durée ni transcription ne plante pas', (
    tester,
  ) async {
    await _configurerTaille(tester);
    _brancherApi((_) => http.Response('{}', 200));
    final podcast =
        feedItemDepuisJson({
              'id': 'p-vide',
              'type': 'podcast',
              'titre': 'Podcast vide',
              'langue': 'fr',
              'auteur': {
                'pseudo': 'Klemi IA',
                'etablissement': '',
                'initiales': 'K',
              },
              'legende': '',
              'nomLangue': 'Français',
              'voix': const [],
              'transcript': const [],
              'dureeSec': 0,
            })
            as PodcastItem;

    await tester.pumpWidget(
      _envelopper(CartePodcast(podcast: podcast, prochain: 'Quiz')),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('00:00'), findsWidgets);
  });

  testWidgets('Le profil utilise l’ID auteur et ouvre un contenu par son ID', (
    tester,
  ) async {
    await _configurerTaille(tester);
    final appels = <String>[];
    _brancherApi((requete) {
      appels.add(requete.url.path);
      if (requete.url.path == '/api/mobile/creators/c-1') {
        return http.Response(
          jsonEncode({
            'id': 'c-1',
            'pseudo': '@prof',
            'nom': 'Prof Koné',
            'etablissement': 'Lycée réel',
            'initiales': 'PK',
            'abonnes': 12,
            'contenus': 1,
            'bio': 'Enseignant.',
            'suivi': false,
          }),
          200,
        );
      }
      if (requete.url.path == '/api/mobile/creators/c-1/contents') {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'f-1',
                'type': 'fiche',
                'titre': 'La révolution française',
                'langue': 'fr',
                'createdAt': '2026-12-06T10:00:00Z',
              },
            ],
            'nextCursor': null,
          }),
          200,
        );
      }
      expect(requete.url.path, '/api/mobile/feed/f-1');
      return http.Response(jsonEncode(feedItemVersJson(_fiche)), 200);
    });
    FeedRepository.brancher(FeedRepository());
    await tester.pumpWidget(
      _envelopper(CarteFiche(fiche: _fiche, prochain: 'Podcast')),
    );

    await tester.tap(find.byKey(const Key('rail-avatar')));
    await tester.pumpAndSettle();

    expect(find.text('Prof Koné'), findsOneWidget);
    await tester.tap(find.text('La révolution française'));
    await tester.pumpAndSettle();

    expect(appels, [
      '/api/mobile/creators/c-1',
      '/api/mobile/creators/c-1/contents',
      '/api/mobile/feed/f-1',
    ]);
    expect(find.byType(CarteFiche), findsOneWidget);
    expect(find.text('Fiche complète'), findsOneWidget);
  });

  testWidgets(
    'Les actions de fiche non disponibles affichent un retour explicite',
    (tester) async {
      await _configurerTaille(tester);
      _brancherApi((_) => http.Response('{}', 200));
      await tester.pumpWidget(
        _envelopper(CarteFiche(fiche: _fiche, prochain: 'Podcast')),
      );

      await tester.tap(find.text('Me tester'));
      await tester.pump();
      expect(
        find.text('La génération d’un quiz depuis cette fiche arrive bientôt.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Écouter'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('La lecture audio de cette fiche arrive bientôt.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('L’export PDF arrive bientôt.'), findsOneWidget);
    },
  );

  testWidgets('Le partage d’un podcast affiche un retour explicite', (
    tester,
  ) async {
    await _configurerTaille(tester);
    _brancherApi((_) => http.Response('{}', 200));
    await tester.pumpWidget(
      _envelopper(CartePodcast(podcast: _podcast, prochain: 'Quiz')),
    );

    await tester.tap(find.text('Partager'));
    await tester.pump();
    expect(find.text('Le partage natif arrive bientôt.'), findsOneWidget);
  });

  testWidgets(
    'Le bouton télécharger d’un podcast est présent et disponible',
    (tester) async {
      await _configurerTaille(tester);
      _brancherApi((_) => http.Response('{}', 200));
      await tester.pumpWidget(
        _envelopper(CartePodcast(podcast: _podcast, prochain: 'Quiz')),
      );

      expect(find.byKey(const Key('podcast-telecharger')), findsOneWidget);
      expect(find.byIcon(Icons.download_outlined), findsOneWidget);
    },
  );
}
