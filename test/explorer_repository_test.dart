import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Repositories/explorer_repository.dart';
import 'package:klemi/Services/explorer_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'le repository conserve les erreurs sans remplacer par des données locales',
    () async {
      final api = ExplorerApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({'statusCode': 500, 'message': 'indisponible'}),
              500,
            ),
          ),
        ),
      );
      final repository = ExplorerRepository(api: api);

      await repository.chargerAccueil(lang: 'fr', langAudio: 'fr');

      expect(repository.createurs, isEmpty);
      expect(repository.contenus, isEmpty);
      expect(repository.erreur?.message, 'indisponible');
      expect(repository.enChargement, isFalse);
    },
  );
}
