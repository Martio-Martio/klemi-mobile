import 'dart:convert';

import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Pages/Profil/forfaits_page.dart';
import 'package:klemi/Pages/Profil/paiement_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Repositories/profile_repository.dart';
import 'package:klemi/Services/billing_api.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('un paiement confirmé recharge le profil et les quotas serveur', (
    tester,
  ) async {
    final appels = <String>[];
    final client = ApiClient(
      baseUrl: 'https://exemple.test/api',
      resoudreLangue: () => 'fr',
      resoudreToken: () async => 'tok',
      client: MockClient((request) async {
        appels.add('${request.method} ${request.url.path}');
        return switch (request.url.path) {
          '/api/mobile/subscription/checkout' => http.Response(
            jsonEncode({'invoiceId': 'inv-1', 'status': 'PENDING'}),
            201,
          ),
          '/api/mobile/subscription/status/inv-1' => http.Response(
            jsonEncode({'status': 'PAID'}),
            200,
          ),
          '/api/mobile/me' => http.Response(
            jsonEncode({
              'profil': {'nom': 'Profil réel'},
              'progression': {'points': 10},
              'forfait': {'code': 'PREMIUM'},
              'preferences': {},
            }),
            200,
          ),
          '/api/mobile/me/generation-quota' => http.Response(
            jsonEncode({
              'forfait': 'PREMIUM',
              'quiz': {'utilise': 1, 'limite': 100, 'restantes': 99},
              'fiche': {'utilise': 2, 'limite': 100, 'restantes': 98},
              'podcast': {'utilise': 0, 'limite': 15, 'restantes': 15},
              'carteMentale': {'utilise': 0, 'limite': -1, 'restantes': -1},
              'resetAt': null,
            }),
            200,
          ),
          _ => http.Response('{"message":"route inconnue"}', 404),
        };
      }),
    );
    final etat = AppState();
    ProfileRepository.brancher(ProfileRepository(api: ProfileApi(client)));
    const forfait = Forfait(
      id: 'PREMIUM',
      nom: 'Premium',
      prixMensuel: 5000,
      prixAnnuel: 50000,
      accroche: '',
      avantages: [],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: etat,
        child: MaterialApp(
          theme: AppTheme.theme(),
          builder: EasyLoading.init(),
          home: PaiementPage(
            forfait: forfait,
            annuel: false,
            api: BillingApi(client),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '70000000');
    await tester.tap(find.text('Payer 5 000 F'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(etat.forfait, 'PREMIUM');
    expect(etat.quotasGeneration[TypeContenu.quiz]?.restantes, 99);
    expect(appels.where((path) => path.endsWith('/mobile/me')).length, 1);
    expect(
      appels.where((path) => path.endsWith('/generation-quota')).length,
      1,
    );
  });
}
