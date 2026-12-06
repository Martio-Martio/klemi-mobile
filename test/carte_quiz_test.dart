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
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/mobile_feed_api.dart';

Map<String, dynamic> _quizJson(int numero) => {
  'id': 'q-1',
  'type': 'quiz',
  'titre': numero == 1 ? 'Capitale de la France' : 'Capitale du Mali',
  'langue': 'fr',
  'auteur': const {
    'pseudo': '@prof',
    'etablissement': 'Lycée',
    'initiales': 'PK',
  },
  'legende': 'Géographie',
  'likes': 12,
  'matiere': 'Géographie',
  'numero': numero,
  'total': 2,
  'reponses': numero == 1 ? ['Paris', 'Lyon'] : ['Bamako', 'Sikasso'],
  'bonneReponse': 0,
  'explication': 'Explication de la question $numero.',
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Question suivante recharge la question courante sans changer de carte',
    (tester) async {
      final appels = <String>[];
      final api = MobileFeedApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((requete) async {
            appels.add('${requete.method} ${requete.url.path}');
            if (requete.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'correct': true,
                  'pointsGagnes': 20,
                  'explication': 'Exact.',
                }),
                200,
              );
            }
            return http.Response(jsonEncode(_quizJson(2)), 200);
          }),
        ),
      );
      var carteSuivanteAppelee = false;
      final quiz = feedItemDepuisJson(_quizJson(1)) as QuizItem;

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AppState(),
          child: MaterialApp(
            theme: AppTheme.theme(),
            home: Scaffold(
              body: CarteQuiz(
                quiz: quiz,
                prochain: 'Fiche de révision',
                onSuivant: () => carteSuivanteAppelee = true,
                api: api,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Avis'), findsOneWidget);
      expect(find.text('318'), findsNothing);

      await tester.tap(find.text('Paris'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Question suivante'));
      await tester.pumpAndSettle();

      expect(find.text('Question 2 / 2 · Géographie'), findsOneWidget);
      expect(find.text('Capitale du Mali'), findsOneWidget);
      expect(find.text('Question suivante'), findsNothing);
      expect(carteSuivanteAppelee, isFalse);
      expect(appels, [
        'POST /api/mobile/feed/q-1/answer',
        'GET /api/mobile/feed/q-1',
      ]);
    },
  );

  testWidgets(
    'Un échec de rechargement conserve la réponse et permet de réessayer',
    (tester) async {
      final api = MobileFeedApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((requete) async {
            if (requete.method == 'POST') {
              return http.Response(
                jsonEncode({
                  'correct': true,
                  'pointsGagnes': 20,
                  'explication': 'Exact.',
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'message': 'Indisponible'}), 500);
          }),
        ),
      );
      final quiz = feedItemDepuisJson(_quizJson(1)) as QuizItem;

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AppState(),
          child: MaterialApp(
            theme: AppTheme.theme(),
            home: Scaffold(
              body: CarteQuiz(
                quiz: quiz,
                prochain: 'Fiche de révision',
                onSuivant: () {},
                api: api,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Paris'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Question suivante'));
      await tester.pumpAndSettle();

      expect(
        find.text('Impossible de charger la question suivante. Réessaie.'),
        findsOneWidget,
      );
      expect(find.text('Question suivante'), findsOneWidget);
      expect(find.text('Question 1 / 2 · Géographie'), findsOneWidget);
    },
  );

  testWidgets('Une réponse refusée ne valide rien et peut être renvoyée', (
    tester,
  ) async {
    var disponible = false;
    final etat = AppState();
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((requete) async {
          if (!disponible) {
            return http.Response(
              jsonEncode({'message': 'Serveur indisponible'}),
              503,
            );
          }
          return http.Response(
            jsonEncode({
              'correct': true,
              'pointsGagnes': 7,
              'explication': 'Confirmé par le serveur.',
            }),
            200,
          );
        }),
      ),
    );
    final quiz = feedItemDepuisJson(_quizJson(1)) as QuizItem;

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: etat,
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CarteQuiz(
              quiz: quiz,
              prochain: 'Fiche de révision',
              onSuivant: () {},
              api: api,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Paris'));
    await tester.pumpAndSettle();

    expect(etat.points, 0);
    expect(find.textContaining('Bonne réponse'), findsNothing);
    expect(find.text('Question suivante'), findsNothing);
    expect(find.text('Réponse non enregistrée. Réessaie.'), findsOneWidget);

    disponible = true;
    await tester.tap(find.text('Paris'));
    await tester.pumpAndSettle();

    expect(etat.points, 7);
    expect(find.text('Bonne réponse ! +7 pts'), findsOneWidget);
    expect(find.text('Confirmé par le serveur.'), findsOneWidget);
  });

  testWidgets('Un like en échec restaure le compteur et affiche une erreur', (
    tester,
  ) async {
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient(
          (_) async =>
              http.Response(jsonEncode({'message': 'Indisponible'}), 500),
        ),
      ),
    );
    final quiz = feedItemDepuisJson(_quizJson(1)) as QuizItem;

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CarteQuiz(
              quiz: quiz,
              prochain: 'Fiche de révision',
              onSuivant: () {},
              api: api,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();

    expect(find.text('12'), findsOneWidget);
    expect(find.text('13'), findsNothing);
    expect(
      find.text('Impossible de modifier le like pour le moment.'),
      findsOneWidget,
    );
  });

  testWidgets('Le résultat utilise les réponses et points de la série jouée', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((requete) async {
          if (requete.method == 'POST') {
            return http.Response(
              jsonEncode({
                'correct': true,
                'pointsGagnes': 20,
                'explication': 'Exact.',
              }),
              200,
            );
          }
          return http.Response(jsonEncode(_quizJson(2)), 200);
        }),
      ),
    );
    final quiz = feedItemDepuisJson(_quizJson(1)) as QuizItem;

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CarteQuiz(
              quiz: quiz,
              prochain: 'Fiche de révision',
              onSuivant: () {},
              api: api,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Paris'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Question suivante'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bamako'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir le résultat'));
    await tester.pumpAndSettle();

    expect(find.text('Série terminée · 2 questions'), findsOneWidget);
    expect(find.text('2/2', findRichText: true), findsOneWidget);
    expect(find.text('+40 pts'), findsOneWidget);
    expect(find.textContaining('72 % des élèves'), findsNothing);

    await tester.ensureVisible(find.text('Partager mon score sur WhatsApp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partager mon score sur WhatsApp'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Le partage natif arrive bientôt.'), findsOneWidget);
  });
}
