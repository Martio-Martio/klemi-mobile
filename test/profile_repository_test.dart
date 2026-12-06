import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/profile_repository.dart';
import 'package:klemi/Services/profile_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProfileApi apiAvec(http.Response Function(http.BaseRequest, int) handler) {
    var appels = 0;
    final mock = MockClient((req) async => handler(req, appels++));
    return ProfileApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: mock,
      ),
    );
  }

  test('charger pousse points/forfait/préférences dans AppState', () async {
    final api = apiAvec((_, _) {
      return http.Response(
        jsonEncode({
          'profil': {'nom': 'A', 'langue': 'en', 'langueAudio': 'ful'},
          'progression': {'points': 999, 'niveau': 7},
          'forfait': {'code': 'PREMIUM'},
          'preferences': {'notifStreak': false, 'lectureAutoPodcast': false},
        }),
        200,
      );
    });
    final repo = ProfileRepository(api: api);
    final etat = AppState();

    await repo.charger(etat);
    expect(etat.points, 999);
    expect(etat.niveau, 7);
    expect(etat.forfait, 'PREMIUM');
    expect(etat.langue.id, 'en');
    expect(etat.langueAudio.id, 'ful');
    expect(etat.notifStreak, isFalse);
    expect(etat.lectureAutoPodcast, isFalse);
    expect(repo.enChargement, isFalse);
  });

  test(
    'charger conserve une erreur visible puis Réessayer recharge le profil',
    () async {
      var appels = 0;
      final api = apiAvec((_, _) {
        if (appels++ == 0) {
          return http.Response('{"message":"Profil indisponible"}', 503);
        }
        return http.Response(
          jsonEncode({
            'profil': {'nom': 'Profil réel'},
            'progression': {'points': 12},
            'forfait': {'code': 'FREE'},
            'preferences': {},
          }),
          200,
        );
      });
      final repo = ProfileRepository(api: api);
      final etat = AppState();

      await repo.charger(etat);
      expect(repo.derniereErreur?.message, 'Profil indisponible');
      expect(etat.profilCharge, isFalse);

      await repo.charger(etat);
      expect(repo.derniereErreur, isNull);
      expect(etat.profilCharge, isTrue);
      expect(etat.nom, 'Profil réel');
    },
  );

  test(
    'chargerCertificats expose les vrais certificats et leurs erreurs',
    () async {
      var appels = 0;
      final api = apiAvec((_, _) {
        if (appels++ == 0) {
          return http.Response('{"message":"Certificats indisponibles"}', 500);
        }
        return http.Response(
          jsonEncode({
            'total': 1,
            'items': [
              {
                'id': 'cert-1',
                'reference': 'REF-1',
                'titre': 'Certificat réel',
                'organisation': 'Organisation réelle',
                'delivreLe': '2026-12-01T00:00:00Z',
                'urlTelechargement': 'https://exemple.test/cert.pdf',
                'urlVerification': 'https://exemple.test/verify/REF-1',
              },
            ],
          }),
          200,
        );
      });
      final repo = ProfileRepository(api: api);

      await repo.chargerCertificats();
      expect(repo.erreurCertificats?.message, 'Certificats indisponibles');
      expect(repo.certificats, isEmpty);

      await repo.chargerCertificats();
      expect(repo.erreurCertificats, isNull);
      expect(repo.totalCertificats, 1);
      expect(repo.certificats.single.titre, 'Certificat réel');
    },
  );

  test(
    'pingStreakSiNecessaire : premier appel du jour → POST, deuxième no-op',
    () async {
      var pings = 0;
      final api = apiAvec((r, _) {
        if (r.url.path.endsWith('/streak/ping')) pings++;
        return http.Response('', 204);
      });
      final repo = ProfileRepository(api: api);

      await repo.pingStreakSiNecessaire();
      await repo.pingStreakSiNecessaire();
      expect(pings, 1);
    },
  );

  test(
    'viderDonnees supprime les certificats et erreurs de la session',
    () async {
      final api = apiAvec(
        (_, _) => http.Response(
          jsonEncode({
            'total': 1,
            'items': [
              {
                'id': 'cert-1',
                'reference': 'REF-1',
                'titre': 'Privé',
                'organisation': 'Organisation',
                'delivreLe': '2026-12-01T00:00:00Z',
                'urlTelechargement': '',
                'urlVerification': '',
              },
            ],
          }),
          200,
        ),
      );
      final repo = ProfileRepository(api: api);
      await repo.chargerCertificats();

      repo.viderDonnees();

      expect(repo.certificats, isEmpty);
      expect(repo.totalCertificats, 0);
      expect(repo.derniereErreur, isNull);
      expect(repo.erreurCertificats, isNull);
    },
  );

  test(
    'mettreAJourPreference optimiste : applique localement, PATCH en arrière-plan',
    () async {
      var patchs = 0;
      Map<String, dynamic>? dernierPatch;
      final api = apiAvec((r, _) {
        if (r is http.Request) {
          patchs++;
          dernierPatch = jsonDecode(r.body) as Map<String, dynamic>;
        }
        return http.Response('{}', 200);
      });
      final repo = ProfileRepository(api: api);

      var local = true;
      final ok = await repo.mettreAJourPreference(
        patch: {'notifStreak': false},
        appliquerLocal: () => local = false,
        rollbackLocal: () => local = true,
      );
      expect(ok, isTrue);
      expect(local, isFalse);
      expect(patchs, 1);
      expect(dernierPatch, {
        'data': {'notifStreak': false},
      });
    },
  );

  test(
    'mettreAJourPreference : si l\'API répond 500, rollback appelé',
    () async {
      final api = apiAvec((r, _) {
        if (r.url.path.endsWith('/preferences')) {
          return http.Response(
            jsonEncode({'statusCode': 500, 'message': 'boom'}),
            500,
          );
        }
        return http.Response('{}', 200);
      });
      final repo = ProfileRepository(api: api);

      var local = true;
      final ok = await repo.mettreAJourPreference(
        patch: {'notifStreak': false},
        appliquerLocal: () => local = false,
        rollbackLocal: () => local = true,
      );
      expect(ok, isFalse);
      expect(local, isTrue); // rollback effectif
    },
  );
}
