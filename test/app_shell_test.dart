import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Pages/app_shell.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Providers/job_tracker_provider.dart';
import 'package:klemi/Repositories/feed_repository.dart';
import 'package:klemi/Services/creation_api.dart';
import 'package:klemi/Services/mobile_feed_api.dart';
import 'package:klemi/Widgets/job_processing_tracker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FeedRepositoryFactice extends FeedRepository {
  int rafraichissements = 0;
  final contenusAssures = <String>[];
  final FeedItem item;

  FeedRepositoryFactice(this.item);

  @override
  Future<EtatFeed> rafraichir(
    TabFeed tab, {
    String? lang,
    String? langAudio,
  }) async {
    if (tab == TabFeed.pourToi) rafraichissements++;
    return etat(tab);
  }

  @override
  Future<FeedItem?> assurerContenu(String id) async {
    contenusAssures.add(id);
    insererContenu(item);
    return item;
  }
}

FeedItem quiz(String id) => feedItemDepuisJson({
  'id': id,
  'type': 'quiz',
  'titre': 'Quiz généré',
  'langue': 'fr',
  'auteur': {'pseudo': 'p', 'etablissement': 'e', 'initiales': 'i'},
  'legende': '',
  'hashtags': [],
  'likes': 0,
  'matiere': 'Histoire',
  'numero': 1,
  'total': 1,
  'reponses': ['a', 'b'],
  'bonneReponse': 0,
  'explication': 'ok',
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FeedRepositoryFactice repo;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.brancher(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => null,
        client: MockClient(
          (_) async => http.Response(
            '{"items":[],"nextCursor":null,"createurs":[],"tendances":[]}',
            200,
          ),
        ),
      ),
    );
    repo = FeedRepositoryFactice(quiz('quiz-cree'));
    FeedRepository.brancher(repo);
  });

  Future<void> afficher(WidgetTester tester, SuiviJobsProvider suivi) async {
    await tester.binding.setSurfaceSize(const Size(900, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(0.8)),
            child: child!,
          ),
          home: AppShell(suiviJobs: suivi),
        ),
      ),
    );
    await tester.pump();
  }

  SuiviJobsProvider provider(
    Future<StatutJob> Function(ReferenceJob job) statut,
  ) => SuiviJobsProvider(
    recupererStatut: statut,
    intervalle: const Duration(days: 1),
  );

  testWidgets('le tracker reste visible après un changement d’onglet', (
    tester,
  ) async {
    final suivi = provider(
      (_) async => const StatutJob(etat: 'active', pourcentage: 20),
    );
    await suivi.demarrer();
    await suivi.ajouter(
      const JobCreation(
        jobId: 'job-1',
        type: TypeCreation.quiz,
        source: SourceTexte('cours'),
        titre: 'Quiz histoire',
      ),
    );
    await afficher(tester, suivi);

    expect(find.byType(JobProcessingTracker), findsOneWidget);
    expect(find.text('1 génération en cours'), findsOneWidget);
    await tester.tap(find.text('Explorer'));
    await tester.pump();
    expect(find.text('1 génération en cours'), findsOneWidget);
  });

  testWidgets('la complétion rafraîchit une fois et Ouvrir résout le contenu', (
    tester,
  ) async {
    var termine = false;
    final suivi = provider(
      (_) async => StatutJob(
        etat: termine ? 'completed' : 'active',
        pourcentage: termine ? 100 : 30,
        contenuId: termine ? 'quiz-cree' : null,
      ),
    );
    await afficher(tester, suivi);
    await suivi.ajouter(
      const JobCreation(
        jobId: 'job-1',
        type: TypeCreation.quiz,
        source: SourceTexte('cours'),
        titre: 'Quiz histoire',
      ),
    );
    await tester.pump();

    termine = true;
    await suivi.actualiser();
    await tester.pump();
    await suivi.actualiser();
    expect(repo.rafraichissements, 1);

    await tester.tap(find.byKey(const Key('tracker-toggle')));
    await tester.pump();
    await tester.tap(find.text('Ouvrir'));
    await tester.pump();
    expect(repo.contenusAssures, ['quiz-cree']);
    expect(find.text('Quiz généré'), findsWidgets);
  });
}
