import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Feed/carte_quiz.dart';
import 'package:klemi/Pages/Feed/feed_page.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Models/social.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/feed_repository.dart';
import 'package:klemi/Services/mobile_feed_api.dart';

Map<String, dynamic> _quiz(String id) => {
  'id': id,
  'type': 'quiz',
  'titre': 'Titre identique',
  'langue': 'fr',
  'createdAt': '2026-12-06T10:00:00Z',
  'auteur': {
    'id': 'c1',
    'pseudo': 'Prof',
    'etablissement': 'École',
    'initiales': 'PR',
  },
  'legende': '',
  'matiere': 'Histoire',
  'numero': 1,
  'total': 1,
  'reponses': ['A', 'B'],
  'bonneReponse': 0,
  'explication': '',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Feed ouvre le contenu demandé par ID et ignore Mes cours côté feed',
    (tester) async {
      var cibleDemandee = false;
      var appelsFeedMesCours = 0;
      final client = ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/mobile/feed/cible') {
            cibleDemandee = true;
            return http.Response(jsonEncode(_quiz('cible')), 200);
          }
          if (path == '/api/mobile/feed') {
            final tab = request.url.queryParameters['tab'];
            if (tab == 'mes-cours') appelsFeedMesCours++;
            return http.Response(
              jsonEncode({
                'items': tab == 'pour-toi' ? [_quiz('autre')] : [],
                'nextCursor': null,
              }),
              200,
            );
          }
          if (path == '/api/mobile/me/courses' ||
              path == '/api/mobile/me/following') {
            return http.Response(
              jsonEncode({'items': [], 'nextCursor': null}),
              200,
            );
          }
          return http.Response(
            jsonEncode({'message': 'inattendu', 'path': path}),
            500,
          );
        }),
      );
      ApiClient.brancher(client);
      final repository = FeedRepository(api: MobileFeedApi(client));
      FeedRepository.brancher(repository);
      final ouverture = ValueNotifier<ContenuResume?>(null);
      addTearDown(ouverture.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AppState(),
          child: MaterialApp(
            theme: AppTheme.theme(),
            home: Scaffold(body: FeedPage(ouverture: ouverture)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ouverture.value = ContenuResume(
        id: 'cible',
        type: TypeContenu.quiz,
        titre: 'Titre identique',
        meta: 'Quiz',
        createurId: 'c1',
        publieLe: DateTime.utc(2026, 12, 6),
      );
      await tester.pumpAndSettle();

      expect(cibleDemandee, isTrue);
      expect(
        tester
            .widgetList<CarteQuiz>(find.byType(CarteQuiz))
            .map((carte) => carte.quiz.id),
        contains('cible'),
      );

      await tester.tap(find.text('Mes cours'));
      await tester.pumpAndSettle();
      expect(appelsFeedMesCours, 0);
    },
  );
}
