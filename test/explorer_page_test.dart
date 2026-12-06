import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Explorer/explorer_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/explorer_repository.dart';
import 'package:klemi/Services/explorer_api.dart';

Map<String, dynamic> _contenu(String id) => {
  'id': id,
  'type': 'quiz',
  'titre': 'Quiz réel $id',
  'langue': 'fr',
  'matiere': 'Histoire',
  'createdAt': '2026-12-06T10:00:00Z',
  'likes': 3,
  'createur': {
    'id': 'c1',
    'pseudo': 'Prof Koné',
    'initiales': 'PK',
    'etablissement': 'Collège réel',
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Explorer recherche via l’API et ouvre le résultat par ID', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? contenuOuvert;
    final typesRecherches = <String?>[];
    final repository = ExplorerRepository(
      api: ExplorerApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            if (request.url.path == '/api/mobile/explore') {
              expectSync(request.url.queryParameters['lang'], 'fr');
              expectSync(request.url.queryParameters['langAudio'], 'bm');
              return http.Response(
                jsonEncode({
                  'createurs': [
                    {
                      'id': 'c1',
                      'pseudo': 'Prof Koné',
                      'nom': 'Prof Koné',
                      'initiales': 'PK',
                      'etablissement': 'Collège réel',
                      'contenus': 1,
                    },
                  ],
                  'tendances': [_contenu('tendance-1')],
                }),
                200,
              );
            }
            expectSync(request.url.path, '/api/mobile/explore/contents');
            expectSync(request.url.queryParameters['q'], 'Soundiata');
            typesRecherches.add(request.url.queryParameters['type']);
            return http.Response(
              jsonEncode({
                'items': [_contenu('resultat-42')],
                'nextCursor': null,
              }),
              200,
            );
          }),
        ),
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: ExplorerPage(
              repository: repository,
              onOuvrir: (contenu) => contenuOuvert = contenu.id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.erreur, isNull, reason: '${repository.erreur}');
    expect(repository.contenus.map((contenu) => contenu.id), ['tendance-1']);
    expect(find.text('Quiz réel tendance-1'), findsOneWidget);
    expect(find.text('Prof Koné'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'Soundiata');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quiz'));
    await tester.pumpAndSettle();

    expect(typesRecherches, [null, 'quiz']);
    expect(find.text('Quiz réel resultat-42'), findsOneWidget);
    await tester.tap(find.text('Quiz réel resultat-42'));
    expect(contenuOuvert, 'resultat-42');
  });

  testWidgets('Explorer affiche une erreur et permet de réessayer', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var echecs = 0;
    final repository = ExplorerRepository(
      api: ExplorerApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            if (echecs++ == 0) {
              return http.Response('{"message":"indisponible"}', 500);
            }
            return http.Response(
              jsonEncode({
                'createurs': [],
                'tendances': [_contenu('apres-erreur')],
              }),
              200,
            );
          }),
        ),
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(body: ExplorerPage(repository: repository)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Réessayer'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Quiz réel apres-erreur'), findsOneWidget);
  });
}
