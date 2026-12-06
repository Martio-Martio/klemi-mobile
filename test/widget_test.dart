import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Auth/langue_page.dart';
import 'package:klemi/Pages/Feed/feed_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/feed_repository.dart';
import 'package:klemi/Widgets/langue_widgets.dart';
import 'package:klemi/main.dart';

Map<String, dynamic> _quizFeedJson() => {
  'id': 'q-test',
  'type': 'quiz',
  'titre':
      "En quelle année l'empire du Mali atteint-il son apogée sous Kankou Moussa ?",
  'langue': 'fr',
  'auteur': {
    'id': 'auteur-test',
    'pseudo': '@prof_test',
    'etablissement': 'Lycée test',
    'initiales': 'PT',
  },
  'legende': 'Révision histoire',
  'likes': 2400,
  'matiere': 'Histoire',
  'numero': 1,
  'total': 1,
  'reponses': ['1235', '1325', '1455', '1591'],
  'bonneReponse': 1,
  'explication': 'Réponse fournie par le serveur de test.',
};

Widget _envelopper(Widget page) {
  return ChangeNotifierProvider(
    create: (_) => AppState(),
    child: MaterialApp(
      theme: AppTheme.theme(),
      home: Scaffold(body: page),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Les pages construites dans l'IndexedStack consomment toutes des
    // enveloppes API valides, même lorsqu'elles ne sont pas visibles.
    ApiClient.brancher(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => null,
        client: MockClient((requete) async {
          if (requete.url.path.endsWith('/answer')) {
            return http.Response(
              '{"correct":true,"pointsGagnes":20,"explication":"Réponse réelle"}',
              200,
            );
          }
          if (requete.method == 'GET' &&
              requete.url.path == '/api/mobile/feed') {
            return http.Response(
              jsonEncode({
                'items': [_quizFeedJson()],
                'nextCursor': null,
              }),
              200,
            );
          }
          return http.Response(
            '{"items":[],"nextCursor":null,"createurs":[],"tendances":[]}',
            200,
          );
        }),
      ),
    );
    FeedRepository.brancher(FeedRepository());
  });

  testWidgets('MyApp démarre sans conflit de ScaffoldMessenger', (
    tester,
  ) async {
    await tester.pumpWidget(MyApp(etat: AppState()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('Le choix de langue propose les cinq langues', (tester) async {
    await tester.binding.setSurfaceSize(const Size(402, 874));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_envelopper(const LanguePage()));
    await tester.pump();

    expect(find.text('Français'), findsOneWidget);
    expect(find.text('Bamanankan'), findsOneWidget);
    final scrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Pular'),
      80,
      scrollable: scrollable,
    );
    await tester.pump();
    expect(find.text('Soso'), findsOneWidget);
    expect(find.text('Pular'), findsOneWidget);
    // Phase 2 : la langue de lecture par défaut est fr (seules fr/en sont des
    // langues de lecture valides). Le CTA affiche donc le libellé français.
    expect(find.text('Commencer'), findsOneWidget);
  });

  testWidgets('Le feed affiche une carte quiz jouable', (tester) async {
    await tester.pumpWidget(_envelopper(const FeedPage()));
    await tester.pump();

    expect(find.text('Pour toi'), findsOneWidget);
    expect(find.textContaining('Kankou Moussa'), findsWidgets);

    await tester.tap(find.text('1325'));
    await tester.pumpAndSettle();
    expect(find.text('Bonne réponse ! +20 pts'), findsOneWidget);
  });

  testWidgets('Le sélecteur de langue défile et enregistre le choix', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    late AppState etat;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => etat = AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => ouvrirSelecteurLangue(context),
                  child: const Text('ouvrir'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('ouvrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Français'), findsOneWidget);
    final scrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Pular'),
      80,
      scrollable: scrollable,
    );
    await tester.pump();
    expect(find.textContaining('Fulɓe'), findsOneWidget);

    await tester.tap(find.text('Pular'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Pular n'est pas une langue de lecture : la lecture reste fr, l'audio
    // passe à ful, et le chip d'interface affiche quand même ce choix.
    expect(etat.langue.id, 'fr');
    expect(etat.langueAudio.id, 'ful');
    expect(etat.langueInterface.id, 'ful');
    expect(find.text('ouvrir'), findsOneWidget);
  });
}
