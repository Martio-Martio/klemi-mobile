import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Profil/parametres_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/profile_repository.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:klemi/Services/stockage_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StockageLocalFactice extends StockageLocal {
  int octets = 3 * 1024 * 1024;

  @override
  Future<int> tailleOctets() async => octets;

  @override
  Future<int> vider() async {
    octets = 0;
    return 0;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'affiche le compte réel, modifie le nom et mesure le cache local',
    (tester) async {
      var nom = 'Fatou Diarra';
      Map<String, dynamic>? patch;
      final api = ProfileApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            if (request.method == 'PATCH') {
              patch = jsonDecode(request.body) as Map<String, dynamic>;
              nom = patch!['nom'] as String;
              return http.Response('{}', 200);
            }
            return http.Response(
              jsonEncode({
                'profil': {
                  'id': 'u1',
                  'nom': nom,
                  'phone': '+223 70 00 00 00',
                  'role': 'STUDENT',
                  'classe': 'Terminale D',
                  'etablissement': 'Lycée réel',
                },
                'progression': {
                  'points': 0,
                  'serieJours': 0,
                  'niveau': 1,
                  'nomNiveau': 'Débutant',
                },
                'forfait': {'code': 'FREE'},
                'preferences': {},
              }),
              200,
            );
          }),
        ),
      );
      final etat = AppState();
      await tester.binding.setSurfaceSize(const Size(500, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: etat,
          child: MaterialApp(
            theme: AppTheme.theme(),
            home: ParametresPage(
              repository: ProfileRepository(api: api),
              stockage: _StockageLocalFactice(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fatou Diarra'), findsOneWidget);
      expect(find.text('+223 70 00 00 00'), findsOneWidget);
      expect(find.text('2 appareils'), findsNothing);
      expect(find.text('Supprimer mon compte'), findsNothing);
      await tester.tap(find.text('Nom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Awa Coulibaly');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(patch, {'nom': 'Awa Coulibaly'});
      expect(etat.nom, 'Awa Coulibaly');
      expect(find.text('Awa Coulibaly'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Stockage utilisé'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('3 Mo'), findsOneWidget);
    },
  );
}
