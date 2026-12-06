import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/social.dart';
import 'package:klemi/Pages/Profil/profil_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/bibliotheque_repository.dart';
import 'package:klemi/Repositories/profile_repository.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _quiz(String id, String titre) => {
  'id': id,
  'type': 'quiz',
  'titre': titre,
  'langue': 'fr',
  'auteur': {
    'id': 'a1',
    'pseudo': 'Prof',
    'etablissement': '',
    'initiales': 'P',
  },
  'legende': '',
  'hashtags': const [],
  'likes': 0,
  'matiere': 'Histoire',
  'numero': 1,
  'total': 5,
  'reponses': const ['A', 'B'],
  'bonneReponse': 0,
  'explication': '',
};

Map<String, dynamic> _entree(String id, String titre, bool horsLigne) => {
  'id': 'save-$id',
  'contentType': 'quiz',
  'contentId': id,
  'savedAt': '2026-12-06T10:00:00Z',
  'offlineAvailable': horsLigne,
  'item': _quiz(id, titre),
};

ProfileApi _api(http.Response Function(http.BaseRequest) handler) => ProfileApi(
  ApiClient(
    baseUrl: 'https://exemple.test/api',
    resoudreLangue: () => 'fr',
    resoudreToken: () async => 'tok',
    client: MockClient((request) async => handler(request)),
  ),
);

http.Response _profil() => http.Response(
  jsonEncode({
    'profil': {
      'id': 'u1',
      'nom': 'Fatou Diarra',
      'phone': '+223 70 00 00 00',
      'role': 'STUDENT',
      'niveauEtudes': 'lycee',
      'classe': 'Terminale D',
      'etablissement': 'Lycée réel',
    },
    'progression': {
      'points': 321,
      'serieJours': 4,
      'niveau': 2,
      'nomNiveau': 'Apprenti',
    },
    'forfait': {'code': 'PREMIUM', 'resetAt': null},
    'preferences': {},
  }),
  200,
);

http.Response _bibliotheque() => http.Response(
  jsonEncode({
    'items': [
      _entree('q1', 'Contenu sauvegardé réel', false),
      _entree('q2', 'Contenu disponible hors ligne', true),
    ],
    'nextCursor': null,
  }),
  200,
);

http.Response _certificats() => http.Response(
  jsonEncode({
    'total': 1,
    'items': [
      {
        'id': 'cert-1',
        'reference': 'REF-REELLE',
        'titre': 'Certificat réel séparé',
        'organisation': 'Organisation réelle',
        'delivreLe': '2026-12-01T00:00:00Z',
        'urlTelechargement': 'https://exemple.test/cert.pdf',
        'urlVerification': 'https://exemple.test/verify/REF-REELLE',
      },
    ],
  }),
  200,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> afficher(
    WidgetTester tester,
    AppState etat,
    ProfileApi api, {
    ValueChanged<ContenuResume>? onOuvrir,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final profile = ProfileRepository(api: api);
    final bibliotheque = BibliothequeRepository(api: api);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: etat,
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: ProfilPage(
              repository: profile,
              bibliotheque: bibliotheque,
              onOuvrir: onOuvrir,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('affiche le profil, la bibliothèque et les certificats API', (
    tester,
  ) async {
    final etat = AppState()..definirNotificationsNonLues(2);
    String? ouvert;
    await afficher(
      tester,
      etat,
      _api(
        (request) => switch (request.url.path) {
          '/api/mobile/me' => _profil(),
          '/api/mobile/me/library' => _bibliotheque(),
          '/api/mobile/me/certificates' => _certificats(),
          _ => http.Response('{"message":"route inconnue"}', 404),
        },
      ),
      onOuvrir: (contenu) => ouvert = contenu.id,
    );

    expect(find.text('Fatou Diarra'), findsOneWidget);
    expect(find.textContaining('Terminale D'), findsWidgets);
    expect(find.textContaining('Lycée réel'), findsWidgets);
    expect(find.text('321'), findsOneWidget);
    expect(find.text('4 j'), findsOneWidget);
    expect(find.text('Klemi PREMIUM'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    expect(find.text('Contenu sauvegardé réel'), findsOneWidget);
    expect(find.text('Certificat réel séparé'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Hors ligne'));
    await tester.pump();
    expect(find.text('Contenu sauvegardé réel'), findsNothing);
    expect(find.text('Contenu disponible hors ligne'), findsOneWidget);
    await tester.tap(find.text('Contenu disponible hors ligne'));
    expect(ouvert, 'q2');
  });

  testWidgets(
    'une panne du profil reste visible et Réessayer recharge les données',
    (tester) async {
      var disponible = false;
      final etat = AppState();
      await afficher(
        tester,
        etat,
        _api((request) {
          if (!disponible) {
            return http.Response('{"message":"Service indisponible"}', 503);
          }
          return switch (request.url.path) {
            '/api/mobile/me' => _profil(),
            '/api/mobile/me/library' => _bibliotheque(),
            '/api/mobile/me/certificates' => _certificats(),
            _ => http.Response('{"message":"route inconnue"}', 404),
          };
        }),
      );

      expect(find.text('Service indisponible'), findsWidgets);
      expect(find.byKey(const Key('profil-reessayer')), findsOneWidget);
      expect(find.text('Aminata Traoré'), findsNothing);

      disponible = true;
      await tester.tap(find.byKey(const Key('profil-reessayer')));
      await tester.pumpAndSettle();
      expect(find.text('Fatou Diarra'), findsOneWidget);
    },
  );
}
