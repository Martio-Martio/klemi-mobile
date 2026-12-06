import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/social.dart';
import 'package:klemi/Pages/Social/profil_createur_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/social_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('le profil se ferme avant de transmettre l’ouverture au feed', (
    tester,
  ) async {
    String? contenuOuvert;
    final api = SocialApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((request) async {
          if (request.url.path == '/api/mobile/creators/c1/contents') {
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'q42',
                    'type': 'quiz',
                    'titre': 'Quiz du profil',
                    'langue': 'fr',
                    'createdAt': '2026-12-06T10:00:00Z',
                  },
                ],
                'nextCursor': null,
              }),
              200,
            );
          }
          expect(request.url.path, '/api/mobile/creators/c1');
          return http.Response(
            jsonEncode({
              'id': 'c1',
              'pseudo': 'Prof Koné',
              'nom': 'Prof Koné',
              'initiales': 'PK',
              'etablissement': 'Collège réel',
              'suivi': false,
            }),
            200,
          );
        }),
      ),
    );
    const createur = Createur(
      id: 'c1',
      pseudo: 'Prof Koné',
      nom: 'Prof Koné',
      etablissement: 'Collège réel',
      initiales: 'PK',
      abonnes: 0,
      contenus: 1,
      bio: '',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfilCreateurPage(
                      createur: createur,
                      api: api,
                      onOuvrir: (contenu) => contenuOuvert = contenu.id,
                    ),
                  ),
                ),
                child: const Text('Ouvrir le profil'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir le profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quiz du profil'));
    await tester.pumpAndSettle();

    expect(contenuOuvert, 'q42');
    expect(find.byType(ProfilCreateurPage), findsNothing);
    expect(find.text('Ouvrir le profil'), findsOneWidget);
  });
}
