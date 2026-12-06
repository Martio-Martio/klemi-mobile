import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Feed/abonnements_page.dart';
import 'package:klemi/Pages/Feed/mes_cours_page.dart';
import 'package:klemi/Providers/app_state.dart';

void main() {
  testWidgets('Entrer le code affiche un retour au lieu de rester muet', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme(),
      home: const Scaffold(body: MesCoursPage()),
    ));

    await tester.scrollUntilVisible(
      find.text('Entrer le code'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Entrer le code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entrer le code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('La gestion des classes arrive bientôt.'), findsOneWidget);
  });

  testWidgets('Gérer les abonnements affiche un retour au lieu de rester muet', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: const Scaffold(body: AbonnementsPage()),
        ),
      ),
    );

    await tester.tap(find.text('Gérer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('La gestion des abonnements arrive bientôt.'), findsOneWidget);
  });
}
