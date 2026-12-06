import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Repositories/bibliotheque_repository.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _item(String id) => {
  'id': id,
  'type': 'quiz',
  'titre': 'Quiz $id',
  'langue': 'fr',
  'auteur': {
    'id': 'auteur-1',
    'pseudo': 'Prof',
    'etablissement': '',
    'initiales': 'P',
  },
  'legende': '',
  'hashtags': const [],
  'likes': 0,
  'matiere': 'Histoire',
  'numero': 1,
  'total': 2,
  'reponses': const ['A', 'B'],
  'bonneReponse': 0,
  'explication': '',
};

Map<String, dynamic> _entree(String id, {bool horsLigne = false}) => {
  'id': 'save-$id',
  'contentType': 'quiz',
  'contentId': id,
  'savedAt': '2026-12-06T10:00:00Z',
  'offlineAvailable': horsLigne,
  'item': _item(id),
};

ProfileApi _api(http.Response Function(http.BaseRequest) handler) => ProfileApi(
  ApiClient(
    baseUrl: 'https://exemple.test/api',
    resoudreLangue: () => 'fr',
    resoudreToken: () async => 'tok',
    client: MockClient((request) async => handler(request)),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('charge les entrées réelles puis ajoute la page suivante', () async {
    final curseurs = <String?>[];
    final repository = BibliothequeRepository(
      api: _api((request) {
        final cursor = request.url.queryParameters['cursor'];
        curseurs.add(cursor);
        return http.Response(
          jsonEncode({
            'items': [_entree(cursor == null ? 'q1' : 'q2', horsLigne: true)],
            'nextCursor': cursor == null ? 'page-2' : null,
          }),
          200,
        );
      }),
    );

    await repository.amorcer();
    await repository.pageSuivante();

    expect(repository.entrees.map((entree) => entree.item.id), ['q1', 'q2']);
    expect(repository.entrees.first.disponibleHorsLigne, isTrue);
    expect(repository.curseurSuivant, isNull);
    expect(curseurs, [null, 'page-2']);
  });

  test(
    'une panne restaure uniquement le cache API et permet de réessayer',
    () async {
      await BibliothequeRepository(
        api: _api(
          (_) => http.Response(
            jsonEncode({
              'items': [_entree('ancien')],
              'nextCursor': null,
            }),
            200,
          ),
        ),
      ).amorcer();

      var enPanne = true;
      final repository = BibliothequeRepository(
        api: _api((_) {
          if (enPanne) return http.Response('{"message":"hors ligne"}', 503);
          return http.Response(
            jsonEncode({
              'items': [_entree('nouveau')],
              'nextCursor': null,
            }),
            200,
          );
        }),
      );

      await repository.amorcer();
      expect(repository.entrees.single.item.id, 'ancien');
      expect(repository.erreur?.message, 'hors ligne');

      enPanne = false;
      await repository.rafraichir();
      expect(repository.entrees.single.item.id, 'nouveau');
      expect(repository.erreur, isNull);
    },
  );

  test('vider supprime les entrées mémoire et le cache utilisateur', () async {
    var disponible = true;
    final repository = BibliothequeRepository(
      api: _api((_) {
        if (!disponible) return http.Response('{"message":"hors ligne"}', 503);
        return http.Response(
          jsonEncode({
            'items': [_entree('prive')],
            'nextCursor': null,
          }),
          200,
        );
      }),
    );
    await repository.amorcer();

    await repository.vider();
    disponible = false;
    await repository.amorcer();

    expect(repository.entrees, isEmpty);
  });
}
