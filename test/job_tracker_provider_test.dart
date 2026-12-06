import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Providers/job_tracker_provider.dart';
import 'package:klemi/Services/api_exception.dart';
import 'package:klemi/Services/creation_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const reference = ReferenceJob(
    jobId: 'job-1',
    type: TypeCreation.quiz,
    sourceType: TypeSourceCreation.texte,
    titre: 'Quiz histoire',
  );

  JobCreation creation({
    String id = 'job-1',
    TypeCreation type = TypeCreation.quiz,
    SourceCreation source = const SourceTexte('Texte source confidentiel'),
    String titre = 'Quiz histoire',
  }) => JobCreation(jobId: id, type: type, source: source, titre: titre);

  SuiviJobsProvider provider({
    required Future<StatutJob> Function(ReferenceJob job) recupererStatut,
    DateTime Function()? maintenant,
    void Function(JobSuivi job)? onComplete,
  }) => SuiviJobsProvider(
    recupererStatut: recupererStatut,
    maintenant: maintenant,
    onComplete: onComplete,
    intervalle: const Duration(days: 1),
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'ajouter persiste uniquement le descripteur léger et notifie le succès',
    () async {
      final completions = <JobSuivi>[];
      final suivi = provider(
        recupererStatut: (_) async => const StatutJob(
          etat: 'COMPLETED',
          pourcentage: 75,
          contenuId: 'quiz-cree',
        ),
        onComplete: completions.add,
      );
      await suivi.demarrer();

      await suivi.ajouter(creation());

      expect(suivi.jobs.single.reference.jobId, 'job-1');
      expect(suivi.jobs.single.termine, isTrue);
      expect(suivi.jobs.single.pourcentage, 100);
      expect(suivi.jobs.single.contenuId, 'quiz-cree');
      expect(completions, hasLength(1));

      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(SuiviJobsProvider.cleStockage)!;
      expect(brut, contains('quiz-cree'));
      expect(brut, isNot(contains('Texte source confidentiel')));
      expect(brut, isNot(contains('sourceRef')));
      await suivi.actualiser();
      expect(completions, hasLength(1));
      suivi.dispose();
    },
  );

  test('ajouter déduplique un identifiant déjà suivi', () async {
    var appels = 0;
    final suivi = provider(
      recupererStatut: (_) async {
        appels++;
        return const StatutJob(etat: 'active', pourcentage: 10);
      },
    );
    await suivi.demarrer();

    await suivi.ajouter(creation());
    await suivi.ajouter(creation());

    expect(suivi.jobs, hasLength(1));
    expect(appels, 1);
    suivi.dispose();
  });

  test('un job actif restauré reprend avec sa source sans fichier', () async {
    final suiviInitial = provider(
      recupererStatut: (_) async =>
          const StatutJob(etat: 'active', pourcentage: 35),
    );
    await suiviInitial.demarrer();
    await suiviInitial.ajouter(
      creation(
        type: TypeCreation.fiche,
        source: SourceImages([File('/tmp/page-privee.jpg')]),
      ),
    );
    suiviInitial.dispose();

    late ReferenceJob referenceRestauree;
    final suiviRestaure = provider(
      recupererStatut: (job) async {
        referenceRestauree = job;
        return const StatutJob(etat: 'done', contenuId: 'fiche-creee');
      },
    );
    await suiviRestaure.demarrer();

    expect(referenceRestauree.sourceType, TypeSourceCreation.images);
    expect(suiviRestaure.jobs.single.termine, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(SuiviJobsProvider.cleStockage),
      isNot(contains('/tmp/page-privee.jpg')),
    );
    suiviRestaure.dispose();
  });

  test(
    'les préférences corrompues sont ignorées sans bloquer les autres jobs',
    () async {
      SharedPreferences.setMockInitialValues({
        SuiviJobsProvider.cleStockage: jsonEncode([
          'invalide',
          {
            'jobId': 'job-valide',
            'type': 'podcast',
            'sourceType': 'fichier',
            'titre': 'Podcast restauré',
            'etat': 'active',
            'pourcentage': 20,
            'creeLe': DateTime.utc(2026).millisecondsSinceEpoch,
            'changeLe': DateTime.utc(2026).millisecondsSinceEpoch,
          },
        ]),
      });
      final suivi = provider(
        maintenant: () => DateTime.utc(2026),
        recupererStatut: (_) async =>
            const StatutJob(etat: 'active', pourcentage: 21),
      );

      await suivi.demarrer();

      expect(suivi.jobs, hasLength(1));
      expect(suivi.jobs.single.reference.type, TypeCreation.podcast);
      expect(suivi.jobs.single.pourcentage, 21);
      suivi.dispose();
    },
  );

  test('plusieurs jobs sont actualisés pendant le même cycle', () async {
    final appels = <String>[];
    final suivi = provider(
      recupererStatut: (job) async {
        appels.add(job.jobId);
        return const StatutJob(etat: 'processing', pourcentage: 40);
      },
    );
    await suivi.demarrer();
    await suivi.ajouter(creation(id: 'job-a'));
    await suivi.ajouter(creation(id: 'job-b'));
    appels.clear();

    await suivi.actualiser();

    expect(appels, containsAll(<String>['job-a', 'job-b']));
    expect(suivi.jobs.map((j) => j.pourcentage), everyElement(40));
    suivi.dispose();
  });

  test('un cycle lent ne chevauche pas le cycle suivant', () async {
    final reponse = Completer<StatutJob>();
    var appels = 0;
    final suivi = provider(
      recupererStatut: (_) {
        appels++;
        return reponse.future;
      },
    );
    await suivi.demarrer();

    final ajout = suivi.ajouter(creation());
    await Future<void>.delayed(Duration.zero);
    await suivi.actualiser();
    expect(appels, 1);

    reponse.complete(const StatutJob(etat: 'active', pourcentage: 10));
    await ajout;
    suivi.dispose();
  });

  for (final etat in ['pending', 'active', 'processing', 'waiting']) {
    test('$etat conserve le suivi actif', () async {
      final suivi = provider(
        recupererStatut: (_) async => StatutJob(etat: etat, pourcentage: 15),
      );
      await suivi.demarrer();
      await suivi.ajouter(creation());
      expect(suivi.jobs.single.actif, isTrue);
      expect(suivi.jobs.single.etat, etat);
      suivi.dispose();
    });
  }

  test('failed intermédiaire reste transitoire', () async {
    final suivi = provider(
      recupererStatut: (_) async => const StatutJob(
        etat: 'failed',
        pourcentage: 55,
        message: 'Nouvel essai',
      ),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    expect(suivi.jobs.single.actif, isTrue);
    expect(suivi.jobs.single.etat, 'processing');
    expect(suivi.jobs.single.pourcentage, 55);
    suivi.dispose();
  });

  test('failed terminal expose son erreur et cesse le polling', () async {
    var appels = 0;
    final suivi = provider(
      recupererStatut: (_) async {
        appels++;
        return const StatutJob(
          etat: 'FAILED',
          pourcentage: 0,
          erreur: 'Échec IA',
        );
      },
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    await suivi.actualiser();
    expect(suivi.jobs.single.echoue, isTrue);
    expect(suivi.jobs.single.erreur, 'Échec IA');
    expect(appels, 1);
    suivi.dispose();
  });

  test('une erreur réseau conserve la progression puis retente', () async {
    var tentative = 0;
    final suivi = provider(
      recupererStatut: (_) async {
        tentative++;
        if (tentative == 1) {
          return const StatutJob(etat: 'active', pourcentage: 45);
        }
        if (tentative == 2) {
          throw const ApiException(statusCode: 0, message: 'Hors ligne');
        }
        return const StatutJob(etat: 'completed', contenuId: 'quiz-cree');
      },
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    await suivi.actualiser();
    expect(suivi.jobs.single.pourcentage, 45);
    expect(suivi.jobs.single.actif, isTrue);
    await suivi.actualiser();
    expect(suivi.jobs.single.termine, isTrue);
    expect(tentative, 3);
    suivi.dispose();
  });

  for (final code in [408, 429, 500, 503]) {
    test('HTTP $code reste temporaire', () async {
      final suivi = provider(
        recupererStatut: (_) async =>
            throw ApiException(statusCode: code, message: 'Temporaire'),
      );
      await suivi.demarrer();
      await suivi.ajouter(creation());
      expect(suivi.jobs.single.actif, isTrue);
      suivi.dispose();
    });
  }

  test('une erreur 400 devient un échec définitif', () async {
    final suivi = provider(
      recupererStatut: (_) async =>
          throw const ApiException(statusCode: 400, message: 'Job invalide'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    expect(suivi.jobs.single.echoue, isTrue);
    expect(suivi.jobs.single.erreur, 'Job invalide');
    suivi.dispose();
  });

  test('404 ne supprime pas immédiatement le job', () async {
    final suivi = provider(
      recupererStatut: (_) async =>
          throw const ApiException(statusCode: 404, message: 'Absent'),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    expect(suivi.jobs.single.actif, isTrue);
    expect(suivi.jobs.single.erreur, isNull);
    suivi.dispose();
  });

  test('une réponse mal formée conserve le dernier état', () async {
    var tentative = 0;
    final suivi = provider(
      recupererStatut: (_) async {
        tentative++;
        if (tentative == 1) {
          return const StatutJob(etat: 'active', pourcentage: 30);
        }
        throw const FormatException('JSON invalide');
      },
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    await suivi.actualiser();
    expect(suivi.jobs.single.actif, isTrue);
    expect(suivi.jobs.single.pourcentage, 30);
    suivi.dispose();
  });

  test(
    'trois minutes sans changement produisent une erreur explicite',
    () async {
      var heure = DateTime.utc(2026);
      var appels = 0;
      final suivi = provider(
        maintenant: () => heure,
        recupererStatut: (_) async {
          appels++;
          return const StatutJob(etat: 'active', pourcentage: 20);
        },
      );
      await suivi.demarrer();
      await suivi.ajouter(creation());
      heure = heure.add(const Duration(minutes: 3));

      await suivi.actualiser();

      expect(suivi.jobs.single.echoue, isTrue);
      expect(suivi.jobs.single.erreur, contains('progression'));
      expect(appels, 1);
      suivi.dispose();
    },
  );

  test('un changement réinitialise le délai de stagnation', () async {
    var heure = DateTime.utc(2026);
    var progression = 20;
    final suivi = provider(
      maintenant: () => heure,
      recupererStatut: (_) async =>
          StatutJob(etat: 'active', pourcentage: progression),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    heure = heure.add(const Duration(minutes: 2));
    progression = 30;
    await suivi.actualiser();
    heure = heure.add(const Duration(minutes: 2));
    await suivi.actualiser();
    expect(suivi.jobs.single.actif, isTrue);
    suivi.dispose();
  });

  test('un job actif expire après vingt-cinq minutes', () async {
    var heure = DateTime.utc(2026);
    final suivi = provider(
      maintenant: () => heure,
      recupererStatut: (_) async =>
          const StatutJob(etat: 'active', pourcentage: 10),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    heure = heure.add(const Duration(minutes: 25));
    await suivi.actualiser();
    expect(suivi.jobs.single.echoue, isTrue);
    expect(suivi.jobs.single.erreur, contains('25 minutes'));
    suivi.dispose();
  });

  test(
    'un succès persisté non traité est signalé une seule fois à la reprise',
    () async {
      final ancien = JobSuivi(
        reference: reference,
        etat: 'completed',
        pourcentage: 100,
        contenuId: 'quiz-cree',
        creeLe: DateTime.utc(2026),
        changeLe: DateTime.utc(2026),
        termineLe: DateTime.utc(2026),
      );
      SharedPreferences.setMockInitialValues({
        SuiviJobsProvider.cleStockage: jsonEncode([ancien.versJson()]),
      });
      final completions = <JobSuivi>[];
      final suivi = provider(
        maintenant: () => DateTime.utc(2026),
        onComplete: completions.add,
        recupererStatut: (_) async =>
            throw StateError('Un succès ne doit plus être interrogé'),
      );

      await suivi.demarrer();
      expect(completions, hasLength(1));
      expect(suivi.jobs.single.completionTraitee, isTrue);
      suivi.dispose();

      final auSecondDemarrage = <JobSuivi>[];
      final nouveau = provider(
        maintenant: () => DateTime.utc(2026),
        onComplete: auSecondDemarrage.add,
        recupererStatut: (_) async => throw StateError('Inatteignable'),
      );
      await nouveau.demarrer();
      expect(auSecondDemarrage, isEmpty);
      nouveau.dispose();
    },
  );

  test('la déconnexion purge les traitements persistés', () async {
    const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (_) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, null),
    );
    SharedPreferences.setMockInitialValues({
      SuiviJobsProvider.cleStockage: '[]',
    });
    final etat = AppState();

    await etat.deconnecter();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SuiviJobsProvider.cleStockage), isNull);
    expect(etat.connecte, isFalse);
  });

  test('seul un job terminal peut être retiré', () async {
    var termine = false;
    final suivi = provider(
      recupererStatut: (_) async => StatutJob(
        etat: termine ? 'completed' : 'active',
        pourcentage: termine ? 100 : 10,
      ),
    );
    await suivi.demarrer();
    await suivi.ajouter(creation());
    await suivi.retirer('job-1');
    expect(suivi.jobs, hasLength(1));
    termine = true;
    await suivi.actualiser();
    await suivi.retirer('job-1');
    expect(suivi.jobs, isEmpty);
    suivi.dispose();
  });
}
