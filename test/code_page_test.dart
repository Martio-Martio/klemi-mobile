import 'package:flutter_test/flutter_test.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Auth/code_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _ObservateurNavigation extends NavigatorObserver {
  int routesEmpilees = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routesEmpilees++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  testWidgets('sans jeton temporaire, la validation ne crée aucune session', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(402, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final etat = AppState();
    final navigation = _ObservateurNavigation();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: etat,
        child: MaterialApp(
          theme: AppTheme.theme(),
          navigatorObservers: [navigation],
          home: const CodePage(),
        ),
      ),
    );
    final routesInitiales = navigation.routesEmpilees;

    for (final chiffre in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(chiffre));
      await tester.pump();
    }
    await tester.tap(find.text('Valider'));

    expect(navigation.routesEmpilees, routesInitiales);
    expect(etat.connecte, isFalse);

    await tester.pump();
    expect(
      find.text('Session de vérification expirée. Recommence la connexion.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
