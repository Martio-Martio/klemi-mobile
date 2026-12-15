import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Pages/Feed/carte_podcast.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/lecteur_podcast.dart';
import 'package:klemi/Services/mobile_feed_api.dart';
import 'package:klemi/Services/telechargements_podcast.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTelechargements extends TelechargementsPodcast {
  final _controleur = StreamController<EtatTelechargement>.broadcast();
  EtatTelechargement etatCourant = const EtatTelechargement();
  final String? _cheminFake;

  _FakeTelechargements({String? cheminLocalInitial})
      : _cheminFake = cheminLocalInitial,
        super(
          repertoire: () async => Directory.systemTemp,
          reseauAutorise: _toujoursEnLigne,
        );

  static Future<bool> _toujoursEnLigne({required bool wifiSeulement}) async =>
      true;

  @override
  Future<String?> cheminLocal(String id) async => _cheminFake;

  @override
  EtatTelechargement etat(String id) => etatCourant;

  @override
  Stream<EtatTelechargement> suivre(String id) => _controleur.stream;

  @override
  Future<void> telecharger(
    String id,
    String url, {
    bool wifiSeulement = true,
  }) async {
    pousserEtat(
      const EtatTelechargement(statut: StatutTelechargement.enCours),
    );
  }

  void pousserEtat(EtatTelechargement e) {
    etatCourant = e;
    _controleur.add(e);
  }
}

class _LecteurPodcastFactice implements LecteurPodcast {
  final _positions = StreamController<Duration>.broadcast();
  final _durees = StreamController<Duration?>.broadcast();
  final _lectures = StreamController<bool>.broadcast();
  final urlsChargees = <String>[];
  final positionsDemandees = <Duration>[];
  final vitesses = <double>[];
  bool echouerChargement = false;
  bool libere = false;

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Stream<Duration?> get durees => _durees.stream;

  @override
  Stream<bool> get lectures => _lectures.stream;

  @override
  Future<Duration?> charger(String url) async {
    if (echouerChargement) throw StateError('Flux illisible');
    urlsChargees.add(url);
    const duree = Duration(seconds: 90);
    _durees.add(duree);
    return duree;
  }

  final fichiersCharges = <String>[];

  @override
  Future<Duration?> chargerFichier(String chemin) async {
    if (echouerChargement) throw StateError('Fichier illisible');
    fichiersCharges.add(chemin);
    const duree = Duration(seconds: 90);
    _durees.add(duree);
    return duree;
  }

  @override
  Future<void> lire() async => _lectures.add(true);

  @override
  Future<void> pauser() async => _lectures.add(false);

  @override
  Future<void> allerA(Duration position) async {
    positionsDemandees.add(position);
    _positions.add(position);
  }

  @override
  Future<void> definirVitesse(double vitesse) async {
    vitesses.add(vitesse);
  }

  @override
  Future<void> dispose() async {
    libere = true;
    await _positions.close();
    await _durees.close();
    await _lectures.close();
  }
}

PodcastItem _podcast({String? audioUrl = 'https://exemple.test/episode.mp3'}) =>
    PodcastItem(
      id: 'p1',
      titre: 'Les mouvements de la Terre',
      langue: 'fr',
      auteur: const Auteur(
        id: 'a1',
        pseudo: '@prof',
        etablissement: 'Lycée réel',
        initiales: 'PR',
      ),
      legende: 'Podcast de sciences',
      nomLangue: 'Français',
      voix: const ['Awa', 'Moussa'],
      transcript: const [
        LigneTranscript('Awa', 'Première phrase', 0),
        LigneTranscript('Moussa', 'Deuxième phrase', 20000),
      ],
      dureeSec: 90,
      audioUrl: audioUrl,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<_LecteurPodcastFactice> afficher(
    WidgetTester tester, {
    String? audioUrl = 'https://exemple.test/episode.mp3',
    bool echouerChargement = false,
  }) async {
    final lecteur = _LecteurPodcastFactice()
      ..echouerChargement = echouerChargement;
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
    );
    final telechargements = TelechargementsPodcast();
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CartePodcast(
              podcast: _podcast(audioUrl: audioUrl),
              prochain: 'Quiz suivant',
              api: api,
              lecteur: lecteur,
              telechargements: telechargements,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return lecteur;
  }

  testWidgets('un podcast sans URL expose un état indisponible', (
    tester,
  ) async {
    final lecteur = await afficher(tester, audioUrl: null);

    expect(lecteur.urlsChargees, isEmpty);
    expect(find.text('Audio indisponible pour ce podcast.'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
  });

  testWidgets(
    'le lecteur réel pilote lecture, position, vitesse et transcript',
    (tester) async {
      final lecteur = await afficher(tester);

      expect(lecteur.urlsChargees, ['https://exemple.test/episode.mp3']);
      expect(find.text('01:30'), findsOneWidget);

      await tester.tap(find.byKey(const Key('podcast-lecture')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.pause), findsOneWidget);

      lecteur._positions.add(const Duration(seconds: 25));
      await tester.pumpAndSettle();
      expect(find.text('00:25'), findsOneWidget);

      // La transcription est masquée par défaut (préférence par podcast) —
      // on la déplie via l'entête pour vérifier la synchro visuelle.
      await tester.tap(find.textContaining('Afficher la transcription'));
      await tester.pumpAndSettle();
      final opacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.text('Deuxième phrase'),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(opacity.opacity, 1);

      await tester.tap(find.byTooltip('Reculer de 15 s'));
      await tester.pumpAndSettle();
      expect(lecteur.positionsDemandees.last, const Duration(seconds: 10));

      await tester.tap(find.byTooltip('Avancer de 15 s'));
      await tester.pumpAndSettle();
      expect(lecteur.positionsDemandees.last, const Duration(seconds: 25));

      await tester.tap(find.text('1×'));
      await tester.pumpAndSettle();
      expect(lecteur.vitesses, [1.25]);
      expect(find.text('1.25×'), findsOneWidget);

      await tester.tap(find.byKey(const Key('podcast-lecture')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      expect(lecteur.libere, isTrue);
    },
  );

  testWidgets('un flux illisible affiche une erreur sans simuler la lecture', (
    tester,
  ) async {
    final lecteur = await afficher(tester, echouerChargement: true);

    expect(lecteur.urlsChargees, isEmpty);
    expect(find.text('Impossible de charger ce podcast.'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('si téléchargé, le lecteur ouvre le fichier local plutôt que l\'URL',
      (tester) async {
    final lecteur = _LecteurPodcastFactice();
    final telechargements =
        _FakeTelechargements(cheminLocalInitial: '/tmp/local/p1.mp3');
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
    );
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CartePodcast(
              podcast: _podcast(),
              prochain: 'Quiz',
              api: api,
              lecteur: lecteur,
              telechargements: telechargements,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(lecteur.urlsChargees, isEmpty);
    expect(lecteur.fichiersCharges, ['/tmp/local/p1.mp3']);
  });

  testWidgets('pendant le téléchargement, le bouton affiche la progression',
      (tester) async {
    final lecteur = _LecteurPodcastFactice();
    final telechargements = _FakeTelechargements();
    final api = MobileFeedApi(
      ApiClient(
        baseUrl: 'https://exemple.test/api',
        resoudreLangue: () => 'fr',
        resoudreToken: () async => 'tok',
        client: MockClient((_) async => http.Response('{}', 200)),
      ),
    );
    await tester.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          home: Scaffold(
            body: CartePodcast(
              podcast: _podcast(),
              prochain: 'Quiz',
              api: api,
              lecteur: lecteur,
              telechargements: telechargements,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Avant : icône download, pas de progression.
    expect(find.byKey(const Key('podcast-telecharger')), findsOneWidget);

    telechargements.pousserEtat(const EtatTelechargement(
      statut: StatutTelechargement.enCours,
      octetsRecus: 50,
      octetsTotal: 100,
    ));
    // Deux pump : un pour drainer le microtask du stream, un pour repeindre.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('50'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
