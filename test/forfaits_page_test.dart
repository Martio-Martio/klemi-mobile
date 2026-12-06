import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Profil/forfaits_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/billing_api.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'une panne plans ne montre aucun tarif local et Réessayer charge l’API',
    (tester) async {
      var disponible = false;
      final api = BillingApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            if (!disponible) {
              return http.Response('{"message":"Plans indisponibles"}', 503);
            }
            return http.Response(
              jsonEncode({
                'plans': [
                  {
                    'id': 'FREE',
                    'nom': 'Gratuit API',
                    'prixMensuel': 0,
                    'prixAnnuel': 0,
                    'accroche': 'Depuis API',
                    'avantages': ['3 quiz'],
                  },
                  {
                    'id': 'PREMIUM',
                    'nom': 'Premium API',
                    'prixMensuel': 7000,
                    'prixAnnuel': 70000,
                    'accroche': 'Depuis API',
                    'avantages': ['Quota réel'],
                  },
                ],
              }),
              200,
            );
          }),
        ),
      );
      final etat = AppState()
        ..definirDepuisProfil(
          const ProfilUtilisateur(
            profil: {},
            progression: {},
            forfait: {'code': 'PREMIUM'},
            preferences: {},
          ),
        );

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: etat,
          child: MaterialApp(
            theme: AppTheme.theme(),
            home: ForfaitsPage(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Plans indisponibles'), findsOneWidget);
      expect(find.text('2 000 F'), findsNothing);
      expect(find.text('5 000 F'), findsNothing);
      expect(find.text('7 000 F'), findsNothing);

      disponible = true;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();

      expect(find.text('Premium API'), findsOneWidget);
      expect(find.text('7 000 F'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('forfait-PREMIUM')),
          matching: find.text('Actuel'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('forfait-FREE')),
          matching: find.text('Actuel'),
        ),
        findsNothing,
      );
    },
  );
}
