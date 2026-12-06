import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Feed/abonnements_page.dart';
import 'package:klemi/Pages/Feed/mes_cours_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/cours_repository.dart';
import 'package:klemi/Repositories/feed_repository.dart';
import 'package:klemi/Services/cours_api.dart';
import 'package:klemi/Services/mobile_feed_api.dart';
import 'package:klemi/Services/social_api.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Mes cours charge les groupes réels et ouvre un contenu par ID', (
    tester,
  ) async {
    String? contenuOuvert;
    final repository = CoursRepository(
      api: CoursApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            expect(request.url.path, '/api/mobile/me/courses');
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'g1',
                    'matiere': 'Histoire 6e A',
                    'classe': 'Collège réel',
                    'enseignant': {
                      'id': 'teacher',
                      'pseudo': 'Prof Koné',
                      'nom': 'Prof',
                      'initiales': 'PK',
                      'etablissement': 'Collège réel',
                    },
                    'chapitres': [
                      {
                        'titre': 'Chapitre réel',
                        'contenus': [
                          {
                            'id': 'q1',
                            'type': 'quiz',
                            'titre': 'Quiz du cours',
                            'langue': 'fr',
                            'createdAt': '2026-12-06T10:00:00Z',
                            'fait': true,
                            'position': 0,
                          },
                        ],
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          }),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme(),
        home: Scaffold(
          body: MesCoursPage(
            repository: repository,
            onOuvrir: (contenu) => contenuOuvert = contenu.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Histoire 6e A'), findsWidgets);
    expect(find.text('1 / 1 contenus'), findsOneWidget);
    expect(find.text('Quiz du cours'), findsOneWidget);
    expect(find.text('Entrer le code'), findsNothing);
    await tester.tap(find.text('Quiz du cours'));
    expect(contenuOuvert, 'q1');
  });

  testWidgets('Abonnements charge les créateurs et nouveautés depuis l’API', (
    tester,
  ) async {
    final client = ApiClient(
      baseUrl: 'https://exemple.test/api',
      resoudreLangue: () => 'fr',
      resoudreToken: () async => 'tok',
      client: MockClient((requete) async {
        if (requete.url.path == '/api/mobile/me/following') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'userId': 'c-1',
                  'pseudo': '@prof',
                  'initiales': 'PK',
                  'since': '2026-12-01T00:00:00Z',
                },
              ],
              'nextCursor': null,
            }),
            200,
          );
        }
        expect(requete.url.path, '/api/mobile/feed');
        expect(requete.url.queryParameters['tab'], 'abonnements');
        expect(requete.url.queryParameters['lang'], 'fr');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'q-1',
                'type': 'quiz',
                'titre': 'Quiz réel',
                'langue': 'fr',
                'createdAt': '2026-12-06T10:00:00Z',
                'auteur': {
                  'id': 'c-1',
                  'pseudo': '@prof',
                  'etablissement': 'Lycée réel',
                  'initiales': 'PK',
                },
                'legende': '',
                'matiere': 'Histoire',
                'numero': 1,
                'total': 1,
                'reponses': ['A', 'B'],
                'bonneReponse': 0,
                'explication': '',
              },
            ],
            'nextCursor': null,
          }),
          200,
        );
      }),
    );
    final repository = FeedRepository(api: MobileFeedApi(client));

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: AbonnementsPage(
              repository: repository,
              api: SocialApi(client),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 abonnements'), findsOneWidget);
    expect(find.text('@prof'), findsOneWidget);
    expect(find.text('Quiz réel'), findsOneWidget);
    expect(find.text('Gérer'), findsNothing);
  });
}
