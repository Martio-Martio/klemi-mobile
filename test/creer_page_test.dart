import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Pages/Creer/creer_page.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/creation_api.dart';
import 'package:klemi/Services/profile_api.dart';

class AppelGeneration {
  final String methode;
  final SourceCreation source;
  final String langue;
  final OptionsCreation options;

  const AppelGeneration(this.methode, this.source, this.langue, this.options);
}

class CreationApiFactice extends CreationApi {
  final List<AppelGeneration> appels;

  CreationApiFactice(this.appels)
    : super(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => null,
        ),
      );

  JobCreation _enregistrer(
    String methode,
    SourceCreation source,
    String langue,
    OptionsCreation options,
  ) {
    appels.add(AppelGeneration(methode, source, langue, options));
    return JobCreation(
      jobId: 'job-test',
      type: switch (methode) {
        'quizFichier' ||
        'quizImages' ||
        'quizYoutube' ||
        'quizTexte' => TypeCreation.quiz,
        'ficheFichier' ||
        'ficheImages' ||
        'ficheYoutube' ||
        'ficheTexte' => TypeCreation.fiche,
        _ => TypeCreation.podcast,
      },
      source: source,
      titre: options.titre ?? 'Contenu de test',
    );
  }

  @override
  Future<JobCreation> genererQuizDepuisFichier(
    SourceFichier source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('quizFichier', source, language, options);

  @override
  Future<JobCreation> genererQuizDepuisImages(
    SourceImages source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('quizImages', source, language, options);

  @override
  Future<JobCreation> genererQuizDepuisYoutube(
    SourceYoutube source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('quizYoutube', source, language, options);

  @override
  Future<JobCreation> genererQuizDepuisTexte(
    SourceTexte source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('quizTexte', source, language, options);

  @override
  Future<JobCreation> genererFicheDepuisFichier(
    SourceFichier source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('ficheFichier', source, language, options);

  @override
  Future<JobCreation> genererFicheDepuisImages(
    SourceImages source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('ficheImages', source, language, options);

  @override
  Future<JobCreation> genererFicheDepuisYoutube(
    SourceYoutube source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('ficheYoutube', source, language, options);

  @override
  Future<JobCreation> genererFicheDepuisTexte(
    SourceTexte source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('ficheTexte', source, language, options);

  @override
  Future<JobCreation> genererPodcast(
    SourceCreation source, {
    required String language,
    required OptionsCreation options,
  }) async => _enregistrer('podcast', source, language, options);
}

class _ImagePickerFactice extends ImagePicker {
  final List<List<XFile>> selections;

  _ImagePickerFactice(this.selections);

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    return selections.removeAt(0);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dossier;
  late List<AppelGeneration> requetes;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dossier = Directory.systemTemp.createTempSync('klemi_creer_test_');
    requetes = [];
  });

  tearDown(() {
    if (dossier.existsSync()) dossier.deleteSync(recursive: true);
  });

  File fichier(String nom, [List<int>? octets]) {
    final f = File('${dossier.path}/$nom');
    f.writeAsBytesSync(octets ?? utf8.encode('contenu de $nom'));
    return f;
  }

  File png(String nom) {
    const transparentPng = <int>[
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      0,
      0,
      0,
      13,
      73,
      72,
      68,
      82,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      1,
      8,
      6,
      0,
      0,
      0,
      31,
      21,
      196,
      137,
      0,
      0,
      0,
      13,
      73,
      68,
      65,
      84,
      8,
      215,
      99,
      248,
      207,
      192,
      240,
      31,
      0,
      5,
      0,
      1,
      255,
      137,
      153,
      61,
      29,
      0,
      0,
      0,
      0,
      73,
      69,
      78,
      68,
      174,
      66,
      96,
      130,
    ];
    return fichier(nom, transparentPng);
  }

  CreationApi api() => CreationApiFactice(requetes);

  Future<Completer<void>> afficher(
    WidgetTester tester, {
    Future<File?> Function(List<String> extensionsAutorisees)? selecteurFichier,
    ImagePicker? imagePicker,
    void Function(JobCreation job)? onJobCree,
    AppState? etat,
  }) async {
    final genere = Completer<void>();
    await tester.binding.setSurfaceSize(const Size(402, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: etat ?? AppState(),
        child: MaterialApp(
          theme: AppTheme.theme(),
          builder: EasyLoading.init(),
          home: Scaffold(
            body: CreerPage(
              api: api(),
              selecteurFichier: selecteurFichier,
              imagePicker: imagePicker,
              onGenere: genere.complete,
              onJobCree: onJobCree,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return genere;
  }

  Future<void> choisirType(WidgetTester tester, String type) async {
    if (type == 'Quiz') return;
    await tester.tap(find.text(type));
    await tester.pump();
  }

  Future<void> choisirSource(WidgetTester tester, String source) async {
    if (source == 'Fichier') return;
    await tester.tap(find.text(source));
    await tester.pump();
  }

  Future<void> soumettre(
    WidgetTester tester,
    String libelle,
    Completer<void> genere,
  ) async {
    await tester.ensureVisible(find.text(libelle));
    await tester.tap(find.text(libelle));
    await tester.pump();
    expect(find.text('Vérifier avant de générer'), findsOneWidget);
    expect(requetes, isEmpty);
    await tester.tap(find.text('Confirmer et générer'));
    await tester.pump();
    await genere.future.timeout(const Duration(seconds: 2));
    await tester.pump();
  }

  Future<void> soumettreSansReponse(WidgetTester tester, String libelle) async {
    await tester.ensureVisible(find.text(libelle));
    await tester.tap(find.text(libelle));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('affiche uniquement le quota réel du type sélectionné', (
    tester,
  ) async {
    final etat = AppState();
    await afficher(tester, etat: etat);

    expect(find.textContaining('générations restantes'), findsNothing);
    expect(find.textContaining('quiz restants'), findsNothing);

    const quota = QuotaRessource(utilise: 0, limite: 10, restantes: 7);
    etat.definirQuota(
      const QuotaGeneration(
        quiz: quota,
        fiche: QuotaRessource(utilise: 0, limite: 10, restantes: 4),
        podcast: QuotaRessource(utilise: 0, limite: 10, restantes: 2),
        carteMentale: quota,
        forfait: 'STUDENT',
      ),
    );
    await tester.pump();

    expect(find.text('7 quiz restants'), findsOneWidget);
    await choisirType(tester, 'Fiche');
    expect(find.text('4 fiches restantes'), findsOneWidget);
  });

  testWidgets('Un formulaire valide demande confirmation avant la génération', (
    tester,
  ) async {
    await afficher(tester);
    await choisirSource(tester, 'Texte');
    await tester.enterText(find.byType(TextField), 'Histoire du Mali');

    await soumettreSansReponse(tester, 'Générer le quiz');

    expect(find.text('Vérifier avant de générer'), findsOneWidget);
    expect(find.text('Type : Quiz'), findsOneWidget);
    expect(find.text('Source : Texte'), findsOneWidget);
    expect(find.text('Langue : Français'), findsOneWidget);
    expect(find.textContaining('10 questions'), findsOneWidget);
    expect(requetes, isEmpty);
  });

  testWidgets('Annuler le récapitulatif ne lance aucune génération', (
    tester,
  ) async {
    await afficher(tester);
    await choisirSource(tester, 'Texte');
    await tester.enterText(find.byType(TextField), 'Histoire du Mali');

    await soumettreSansReponse(tester, 'Générer le quiz');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(find.text('Vérifier avant de générer'), findsNothing);
    expect(requetes, isEmpty);

    await soumettreSansReponse(tester, 'Générer le quiz');
    expect(find.text('Vérifier avant de générer'), findsOneWidget);
    expect(requetes, isEmpty);
  });

  for (final type in ['Quiz', 'Fiche', 'Podcast']) {
    testWidgets('$type masque la source YouTube', (tester) async {
      await afficher(tester);
      await choisirType(tester, type);

      expect(find.text('YouTube'), findsNothing);
      expect(find.text('Fichier'), findsOneWidget);
      expect(find.text('Texte'), findsOneWidget);
    });
  }

  final casTexte = <(String, String, String)>[
    ('Quiz', 'Générer le quiz', 'quizTexte'),
    ('Fiche', 'Générer la fiche', 'ficheTexte'),
    ('Podcast', 'Générer le podcast', 'podcast'),
  ];
  for (final cas in casTexte) {
    testWidgets(
      '${cas.$1} depuis texte affiche le formulaire et envoie la saisie',
      (tester) async {
        final genere = await afficher(tester);
        await choisirType(tester, cas.$1);
        await choisirSource(tester, 'Texte');

        expect(find.byType(TextField), findsOneWidget);
        await tester.enterText(
          find.byType(TextField),
          '  La révolution de 1791  ',
        );
        await soumettre(tester, cas.$2, genere);

        expect(requetes, hasLength(1));
        final appel = requetes.single;
        expect(appel.methode, cas.$3);
        expect((appel.source as SourceTexte).texte, 'La révolution de 1791');
        expect(appel.langue, cas.$1 == 'Podcast' ? 'bm' : 'fr');
      },
    );
  }

  final casFichier = <(String, String, String, String, List<String>)>[
    (
      'Quiz',
      'Générer le quiz',
      'quizFichier',
      'cours.pdf',
      ['pdf', 'docx', 'pptx'],
    ),
    (
      'Fiche',
      'Générer la fiche',
      'ficheFichier',
      'cours.docx',
      ['pdf', 'docx', 'pptx'],
    ),
    ('Podcast', 'Générer le podcast', 'podcast', 'cours.pdf', ['pdf']),
  ];
  for (final cas in casFichier) {
    testWidgets(
      '${cas.$1} depuis fichier sélectionne et téléverse le vrai document',
      (tester) async {
        final document = fichier(cas.$4);
        late List<String> extensionsRecues;
        final genere = await afficher(
          tester,
          selecteurFichier: (extensions) async {
            extensionsRecues = extensions;
            return document;
          },
        );
        await choisirType(tester, cas.$1);

        expect(find.text('Choisir un fichier'), findsOneWidget);
        expect(find.text('cours_histoire_3e.pdf'), findsNothing);
        await tester.tap(find.text('Choisir un fichier'));
        await tester.pump();
        expect(extensionsRecues, cas.$5);
        expect(find.text(cas.$4), findsOneWidget);

        await soumettre(tester, cas.$2, genere);
        expect(requetes, hasLength(1));
        final appel = requetes.single;
        expect(appel.methode, cas.$3);
        expect((appel.source as SourceFichier).fichier.path, document.path);
        expect(appel.langue, cas.$1 == 'Podcast' ? 'bm' : 'fr');
      },
    );
  }

  final casPhotos = <(String, String, String)>[
    ('Quiz', 'Générer le quiz', 'quizImages'),
    ('Fiche', 'Générer la fiche', 'ficheImages'),
  ];
  for (final cas in casPhotos) {
    testWidgets(
      '${cas.$1} depuis photos envoie toutes les images dans leur ordre',
      (tester) async {
        final images = [png('page1.png'), png('page2.png'), png('page3.png')];
        final picker = _ImagePickerFactice([
          images.map((f) => XFile(f.path)).toList(),
        ]);
        final genere = await afficher(tester, imagePicker: picker);
        await choisirType(tester, cas.$1);
        await choisirSource(tester, 'Photo du cours');

        await tester.tap(find.text('Ajoute des photos de ton cours'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.text('Importer depuis la galerie'));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();

        expect(find.byType(Image), findsNWidgets(3));
        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);

        await soumettre(tester, cas.$2, genere);
        expect(requetes, hasLength(1));
        final appel = requetes.single;
        expect(appel.methode, cas.$3);
        final source = appel.source as SourceImages;
        expect(source.images.map((f) => f.path), images.map((f) => f.path));
        expect(appel.langue, 'fr');
      },
    );
  }

  testWidgets('le job créé est transmis au suivi global avant le retour', (
    tester,
  ) async {
    final jobs = <JobCreation>[];
    final genere = await afficher(tester, onJobCree: jobs.add);
    await choisirSource(tester, 'Texte');
    await tester.enterText(find.byType(TextField), 'Histoire du Mali');

    await soumettre(tester, 'Générer le quiz', genere);

    expect(jobs, hasLength(1));
    expect(jobs.single.jobId, 'job-test');
    expect(jobs.single.type, TypeCreation.quiz);
    expect(find.textContaining('suivi'), findsOneWidget);
  });

  testWidgets('Texte vide ne lance aucune génération', (tester) async {
    await afficher(tester);
    await choisirSource(tester, 'Texte');
    await tester.enterText(find.byType(TextField), '   ');
    await soumettreSansReponse(tester, 'Générer le quiz');
    expect(requetes, isEmpty);
    expect(find.text('Vérifier avant de générer'), findsNothing);
    expect(find.textContaining('texte'), findsWidgets);
  });

  testWidgets('Fichier manquant ne lance aucune génération', (tester) async {
    await afficher(tester, selecteurFichier: (_) async => null);
    await soumettreSansReponse(tester, 'Générer le quiz');
    expect(requetes, isEmpty);
    expect(find.text('Vérifier avant de générer'), findsNothing);
    expect(find.textContaining('fichier'), findsWidgets);
  });

  testWidgets('Aucune photo ne lance aucune génération', (tester) async {
    await afficher(tester);
    await choisirSource(tester, 'Photo du cours');
    await soumettreSansReponse(tester, 'Générer le quiz');
    expect(requetes, isEmpty);
    expect(find.text('Vérifier avant de générer'), findsNothing);
    expect(find.textContaining('au moins une photo'), findsOneWidget);
  });

  testWidgets('Podcast avec photos reste refusé sans appel API', (
    tester,
  ) async {
    final images = [png('page1.png')];
    final picker = _ImagePickerFactice([
      images.map((f) => XFile(f.path)).toList(),
    ]);
    await afficher(tester, imagePicker: picker);
    await choisirSource(tester, 'Photo du cours');
    await tester.tap(find.text('Ajoute des photos de ton cours'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Importer depuis la galerie'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    await choisirType(tester, 'Podcast');

    await soumettreSansReponse(tester, 'Générer le podcast');
    expect(requetes, isEmpty);
    expect(find.text('Vérifier avant de générer'), findsNothing);
    expect(
      find.textContaining('podcasts ne se génèrent pas depuis des photos'),
      findsOneWidget,
    );
  });
}
