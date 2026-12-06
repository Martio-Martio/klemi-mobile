import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Services/explorer_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  ApiClient clientAvec(http.Response Function(http.BaseRequest) handler) =>
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((request) async => handler(request)),
      );

  test('getExplore parse les créateurs et tendances réels', () async {
    final api = ExplorerApi(
      clientAvec((request) {
        expect(request.url.path, '/api/mobile/explore');
        expect(request.url.queryParameters['langAudio'], 'bm');
        return http.Response(
          jsonEncode({
            'createurs': [
              {
                'id': 'c1',
                'pseudo': 'Prof Koné',
                'nom': 'Prof',
                'etablissement': 'Lycée réel',
                'initiales': 'PK',
                'abonnes': 12,
                'contenus': 3,
                'suivi': false,
              },
            ],
            'tendances': [
              {
                'id': 'q1',
                'type': 'quiz',
                'titre': 'Histoire : Soundiata',
                'langue': 'fr',
                'matiere': 'Histoire',
                'createdAt': '2026-12-06T10:00:00Z',
                'likes': 4,
                'createur': {
                  'id': 'c1',
                  'pseudo': 'Prof Koné',
                  'etablissement': 'Lycée réel',
                  'initiales': 'PK',
                },
              },
            ],
          }),
          200,
        );
      }),
    );

    final result = await api.getExplore(lang: 'fr', langAudio: 'bm');

    expect(result.createurs.single.id, 'c1');
    expect(result.tendances.single.id, 'q1');
    expect(result.tendances.single.createurPseudo, 'Prof Koné');
    expect(result.tendances.single.matiere, 'Histoire');
  });

  test('rechercher envoie tous les filtres et le curseur', () async {
    late Uri uri;
    final api = ExplorerApi(
      clientAvec((request) {
        uri = request.url;
        return http.Response(
          jsonEncode({'items': const [], 'nextCursor': 'page-2'}),
          200,
        );
      }),
    );

    final page = await api.rechercher(
      q: 'soundiata',
      type: TypeContenu.fiche,
      matiere: 'Histoire',
      cursor: 'page-1',
      lang: 'fr',
      langAudio: 'fr',
    );

    expect(uri.path, '/api/mobile/explore/contents');
    expect(uri.queryParameters, {
      'q': 'soundiata',
      'type': 'fiche',
      'matiere': 'Histoire',
      'cursor': 'page-1',
      'limit': '20',
      'lang': 'fr',
      'langAudio': 'fr',
    });
    expect(page.curseurSuivant, 'page-2');
  });
}
