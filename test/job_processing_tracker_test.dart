import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Providers/job_tracker_provider.dart';
import 'package:klemi/Services/creation_api.dart';
import 'package:klemi/Widgets/job_processing_tracker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  SuiviJobsProvider provider(
    Future<StatutJob> Function(ReferenceJob job) statut,
  ) {
    final suivi = SuiviJobsProvider(
      recupererStatut: statut,
      intervalle: const Duration(days: 1),
    );
    addTearDown(suivi.dispose);
    return suivi;
  }

  _SuiviJobsProviderCompteur providerCompteur(
    Future<StatutJob> Function(ReferenceJob job) statut,
  ) {
    final suivi = _SuiviJobsProviderCompteur(statut);
    addTearDown(suivi.dispose);
    return suivi;
  }

  JobCreation creation(String id, TypeCreation type) => JobCreation(
    jobId: id,
    type: type,
    source: const SourceTexte('cours'),
    titre: 'Contenu $id',
  );

  Future<void> afficher(
    WidgetTester tester,
    SuiviJobsProvider suivi, {
    Future<void> Function(JobSuivi job)? onOuvrir,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme(),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: JobProcessingTracker(suivi: suivi, onOuvrir: onOuvrir),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('aucun job ne rend aucune carte', (tester) async {
    final suivi = provider((_) async => const StatutJob(etat: 'active'));
    await afficher(tester, suivi);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('la carte réduite puis développée présente plusieurs jobs', (
    tester,
  ) async {
    final suivi = provider(
      (_) async => const StatutJob(
        etat: 'active',
        pourcentage: 40,
        message: 'Analyse du cours',
      ),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await suivi.ajouter(creation('fiche-1', TypeCreation.fiche));
    await afficher(tester, suivi);

    expect(find.text('2 générations en cours'), findsOneWidget);
    expect(find.text('Contenu quiz-1'), findsNothing);

    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();

    expect(find.text('Suivi des générations'), findsOneWidget);
    expect(find.text('Contenu quiz-1'), findsOneWidget);
    expect(find.text('Contenu fiche-1'), findsOneWidget);
    expect(find.text('40 %'), findsNWidgets(2));
    expect(find.text('Analyse du cours'), findsNWidgets(2));
  });

  testWidgets('un succès peut ouvrir le contenu et être masqué', (
    tester,
  ) async {
    final suivi = provider(
      (_) async => const StatutJob(etat: 'completed', contenuId: 'quiz-cree'),
    );
    final ouvertures = <String>[];
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await afficher(
      tester,
      suivi,
      onOuvrir: (job) async => ouvertures.add(job.contenuId!),
    );
    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();

    expect(find.text('Génération terminée'), findsOneWidget);
    await tester.tap(find.text('Ouvrir'));
    await tester.pump();
    expect(ouvertures, ['quiz-cree']);

    await tester.tap(find.byKey(const Key('fermer-quiz-1')));
    await tester.pump();
    expect(suivi.jobs, isEmpty);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('un succès disparaît après quatre secondes et du stockage', (
    tester,
  ) async {
    var statut = const StatutJob(etat: 'active', pourcentage: 40);
    final suivi = provider((_) async => statut);
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await afficher(tester, suivi);

    statut = const StatutJob(etat: 'completed', contenuId: 'quiz-cree');
    await suivi.actualiser();
    await tester.pump();

    expect(find.text('Génération terminée'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Génération terminée'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();

    expect(suivi.jobs, isEmpty);
    expect(find.byType(Card), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    final stockes =
        jsonDecode(prefs.getString(SuiviJobsProvider.cleStockage) ?? '[]')
            as List<dynamic>;
    expect(stockes, isEmpty);
  });

  testWidgets('un succès restauré expire sans nouvel appel réseau', (
    tester,
  ) async {
    final maintenant = DateTime.utc(2026, 1, 1);
    final job = JobSuivi(
      reference: const ReferenceJob(
        jobId: 'fiche-1',
        type: TypeCreation.fiche,
        sourceType: TypeSourceCreation.texte,
        titre: 'Contenu fiche-1',
      ),
      etat: 'completed',
      pourcentage: 100,
      contenuId: 'fiche-cree',
      creeLe: maintenant,
      changeLe: maintenant,
      termineLe: maintenant,
      completionTraitee: true,
    );
    SharedPreferences.setMockInitialValues({
      SuiviJobsProvider.cleStockage: jsonEncode([job.versJson()]),
    });
    var appelsReseau = 0;
    final suivi = provider((_) async {
      appelsReseau++;
      return const StatutJob(etat: 'active');
    });

    await suivi.demarrer();
    await afficher(tester, suivi);

    expect(appelsReseau, 0);
    expect(find.text('Génération terminée'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump();

    expect(suivi.jobs, isEmpty);
    expect(find.byType(Card), findsNothing);
    expect(appelsReseau, 0);
    final prefs = await SharedPreferences.getInstance();
    final stockes =
        jsonDecode(prefs.getString(SuiviJobsProvider.cleStockage) ?? '[]')
            as List<dynamic>;
    expect(stockes, isEmpty);
  });

  testWidgets('un succès expire sans retirer un job actif', (tester) async {
    final suivi = provider(
      (job) async => job.jobId == 'quiz-actif'
          ? const StatutJob(etat: 'active', pourcentage: 40)
          : const StatutJob(etat: 'completed', contenuId: 'fiche-cree'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-actif', TypeCreation.quiz));
    await suivi.ajouter(creation('fiche-terminee', TypeCreation.fiche));
    await afficher(tester, suivi);
    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();

    expect(find.text('Contenu quiz-actif'), findsOneWidget);
    expect(find.text('Contenu fiche-terminee'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump();

    expect(suivi.jobs, hasLength(1));
    expect(suivi.jobs.single.jobId, 'quiz-actif');
    expect(suivi.jobs.single.actif, isTrue);
    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Contenu quiz-actif'), findsOneWidget);
    expect(find.text('Contenu fiche-terminee'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    final stockes =
        jsonDecode(prefs.getString(SuiviJobsProvider.cleStockage) ?? '[]')
            as List<dynamic>;
    expect(stockes, hasLength(1));
    expect(stockes.single['jobId'], 'quiz-actif');
    expect(stockes.single['etat'], 'active');
    expect(tester.takeException(), isNull);
  });

  testWidgets('plusieurs rebuilds conservent une seule expiration', (
    tester,
  ) async {
    final suivi = providerCompteur(
      (_) async => const StatutJob(etat: 'completed', contenuId: 'quiz-cree'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await afficher(tester, suivi);

    for (var i = 0; i < 3; i++) {
      suivi.notifyListeners();
      await tester.pump(const Duration(seconds: 1));
      expect(suivi.retraits, 0);
      expect(find.text('Génération terminée'), findsOneWidget);
    }
    suivi.notifyListeners();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();

    expect(suivi.retraits, 1);
    expect(suivi.jobs, isEmpty);
    expect(find.byType(Card), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(suivi.retraits, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fermer le dernier succès annule son ancienne expiration', (
    tester,
  ) async {
    final suivi = providerCompteur(
      (_) async => const StatutJob(etat: 'completed', contenuId: 'quiz-cree'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await afficher(tester, suivi);
    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('fermer-quiz-1')));
    await tester.pump();
    await tester.pump();

    expect(suivi.retraits, 1);
    expect(suivi.jobs, isEmpty);
    expect(find.byType(Card), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(suivi.retraits, 1);
    expect(suivi.jobs, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('détruire le tracker annule son expiration en cours', (
    tester,
  ) async {
    final suivi = providerCompteur(
      (_) async => const StatutJob(etat: 'completed', contenuId: 'quiz-cree'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('quiz-1', TypeCreation.quiz));
    await afficher(tester, suivi);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(suivi.retraits, 0);
    expect(suivi.jobs, hasLength(1));
    expect(suivi.jobs.single.jobId, 'quiz-1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('un échec terminal affiche son erreur et peut être fermé', (
    tester,
  ) async {
    final suivi = provider(
      (_) async =>
          const StatutJob(etat: 'failed', erreur: 'Génération indisponible'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation('podcast-1', TypeCreation.podcast));
    await afficher(tester, suivi);
    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();

    expect(find.text('Génération indisponible'), findsOneWidget);
    expect(find.text('Ouvrir'), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(Card), findsOneWidget);
    expect(find.text('Génération indisponible'), findsOneWidget);
    expect(suivi.jobs, hasLength(1));
    await tester.tap(find.byKey(const Key('fermer-podcast-1')));
    await tester.pump();
    expect(suivi.jobs, isEmpty);
  });

  testWidgets('la liste reste sans overflow sur un petit écran', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final suivi = provider(
      (_) async => const StatutJob(etat: 'active', pourcentage: 10),
    );
    await suivi.demarrer();
    for (var i = 0; i < 8; i++) {
      await suivi.ajouter(creation('job-$i', TypeCreation.values[i % 3]));
    }
    await afficher(tester, suivi);
    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(ListView), findsOneWidget);
  });
}

class _SuiviJobsProviderCompteur extends SuiviJobsProvider {
  _SuiviJobsProviderCompteur(RecupererStatutJob recupererStatut)
    : super(
        recupererStatut: recupererStatut,
        intervalle: const Duration(days: 1),
      );

  int retraits = 0;

  @override
  Future<void> retirer(String jobId) async {
    retraits++;
    await super.retirer(jobId);
  }
}
