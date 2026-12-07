import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Services/telechargements_podcast.dart';

/// Faux client HTTP qui livre un stream contrôlable + enregistre les requêtes
/// reçues (utile pour vérifier les headers Range sur reprise).
class _FakeClient extends http.BaseClient {
  final List<List<int>> chunks;
  final int statusCode;
  final List<http.BaseRequest> requetes = [];
  bool bloquerAvantFin = false;
  final _bloqueur = Completer<void>();

  _FakeClient({required this.chunks, this.statusCode = 200});

  void libererBlocage() {
    if (!_bloqueur.isCompleted) _bloqueur.complete();
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requetes.add(request);
    final controller = StreamController<List<int>>();
    final contentLength = chunks.fold<int>(0, (a, c) => a + c.length);
    final reponse = http.StreamedResponse(
      controller.stream,
      statusCode,
      contentLength: statusCode >= 400 ? null : contentLength,
      request: request,
    );
    unawaited(() async {
      for (final chunk in chunks) {
        if (bloquerAvantFin) {
          await _bloqueur.future;
          bloquerAvantFin = false;
        }
        controller.add(chunk);
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await controller.close();
    }());
    return reponse;
  }
}

Future<bool> _toujoursEnLigne({required bool wifiSeulement}) async => true;

Future<bool> _jamaisEnLigne({required bool wifiSeulement}) async => false;

Directory _tempDir() => Directory.systemTemp.createTempSync('klemi_dl_test_');

void main() {
  late Directory repertoire;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repertoire = _tempDir();
  });

  tearDown(() {
    if (repertoire.existsSync()) {
      repertoire.deleteSync(recursive: true);
    }
  });

  group('TelechargementsPodcast — DL nominal', () {
    test('écrit le fichier et marque l\'état comme téléchargé', () async {
      final chunks = [
        [1, 2, 3, 4],
        [5, 6, 7, 8],
      ];
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: chunks),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      await service.telecharger('p1', 'https://exemple.test/p1.mp3');

      expect(service.etat('p1').statut, StatutTelechargement.telecharge);
      final chemin = await service.cheminLocal('p1');
      expect(chemin, isNotNull);
      final fichier = File(chemin!);
      expect(await fichier.exists(), isTrue);
      expect(await fichier.readAsBytes(), equals([1, 2, 3, 4, 5, 6, 7, 8]));
      expect(await File('$chemin.part').exists(), isFalse);
    });

    test('émet au moins un event `telecharge` sur suivre()', () async {
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: [
          [1, 2, 3]
        ]),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      final attendu = expectLater(
        service.suivre('p1'),
        emitsThrough(predicate<EtatTelechargement>(
            (e) => e.statut == StatutTelechargement.telecharge)),
      );
      await service.telecharger('p1', 'https://exemple.test/p1.mp3');
      await attendu;
    });
  });

  group('TelechargementsPodcast — erreurs', () {
    test('HTTP 404 → état erreur, aucun fichier gardé', () async {
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: const [], statusCode: 404),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      await service.telecharger('ghost', 'https://exemple.test/x.mp3');
      expect(service.etat('ghost').statut, StatutTelechargement.erreur);
      expect(await service.cheminLocal('ghost'), isNull);
    });

    test('réseau refusé → erreur sans requête HTTP', () async {
      final client = _FakeClient(chunks: const [
        [1]
      ]);
      final service = TelechargementsPodcast(
        client: client,
        repertoire: () async => repertoire,
        reseauAutorise: _jamaisEnLigne,
      );

      await service.telecharger('p1', 'https://exemple.test/p1.mp3',
          wifiSeulement: true);
      expect(client.requetes, isEmpty);
      expect(service.etat('p1').statut, StatutTelechargement.erreur);
    });
  });

  group('TelechargementsPodcast — suppression + purge', () {
    test('supprimer efface le fichier et retire l\'entrée d\'index', () async {
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: [
          [9, 9, 9]
        ]),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      await service.telecharger('p1', 'https://exemple.test/p1.mp3');
      final chemin = (await service.cheminLocal('p1'))!;
      expect(await File(chemin).exists(), isTrue);

      await service.supprimer('p1');
      expect(await service.cheminLocal('p1'), isNull);
      expect(await File(chemin).exists(), isFalse);
    });

    test('purgerTout supprime tous les podcasts téléchargés', () async {
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: [
          [1]
        ]),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );
      await service.telecharger('a', 'https://exemple.test/a.mp3');
      await service.telecharger('b', 'https://exemple.test/b.mp3');
      expect(await service.nombreTelecharges(), 2);

      await service.purgerTout();
      expect(await service.nombreTelecharges(), 0);
      expect(await service.tailleOccupeeOctets(), 0);
    });
  });

  group('TelechargementsPodcast — reprise Range', () {
    test('envoie Range: bytes=N- quand un .part existe', () async {
      final partiel = File('${repertoire.path}/p1.mp3.part');
      await partiel.writeAsBytes([1, 2, 3, 4]);

      final client = _FakeClient(
        chunks: [
          [5, 6, 7, 8]
        ],
        statusCode: 206,
      );
      final service = TelechargementsPodcast(
        client: client,
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      await service.telecharger('p1', 'https://exemple.test/p1.mp3');

      expect(client.requetes.first.headers['range'], 'bytes=4-');
      final fichier = File((await service.cheminLocal('p1'))!);
      expect(await fichier.readAsBytes(), equals([1, 2, 3, 4, 5, 6, 7, 8]));
    });

    test('serveur ignore Range (200 OK) → on repart de zéro', () async {
      final partiel = File('${repertoire.path}/p1.mp3.part');
      await partiel.writeAsBytes([9, 9, 9, 9]);

      final client = _FakeClient(chunks: [
        [1, 2, 3, 4]
      ]);
      final service = TelechargementsPodcast(
        client: client,
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      await service.telecharger('p1', 'https://exemple.test/p1.mp3');
      final fichier = File((await service.cheminLocal('p1'))!);
      expect(await fichier.readAsBytes(), equals([1, 2, 3, 4]));
    });
  });

  group('TelechargementsPodcast — annulation', () {
    test('annuler coupe le DL en cours et supprime le .part', () async {
      final client = _FakeClient(chunks: [
        [1, 2],
        [3, 4, 5],
      ])
        ..bloquerAvantFin = true;
      final service = TelechargementsPodcast(
        client: client,
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      final dl = service.telecharger('p1', 'https://exemple.test/p1.mp3');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await service.annuler('p1');
      client.libererBlocage();
      await dl;

      expect(service.etat('p1').statut, StatutTelechargement.aucun);
      expect(
        File('${repertoire.path}/p1.mp3.part').existsSync(),
        isFalse,
      );
    });
  });

  group('TelechargementsPodcast — purge au démarrage', () {
    test('entrée d\'index dont le fichier a disparu est ignorée', () async {
      SharedPreferences.setMockInitialValues({
        'telechargementsPodcast_v1': jsonEncode({'ghost': 'ghost.mp3'}),
      });
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: const []),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      expect(await service.cheminLocal('ghost'), isNull);
      expect(await service.nombreTelecharges(), 0);
    });
  });

  group('TelechargementsPodcast — multi-abonnés', () {
    test('deux abonnés reçoivent le même event final', () async {
      final service = TelechargementsPodcast(
        client: _FakeClient(chunks: [
          [1, 2, 3]
        ]),
        repertoire: () async => repertoire,
        reseauAutorise: _toujoursEnLigne,
      );

      final attendu = Future.wait([
        expectLater(
          service.suivre('p1'),
          emitsThrough(predicate<EtatTelechargement>(
              (e) => e.statut == StatutTelechargement.telecharge)),
        ),
        expectLater(
          service.suivre('p1'),
          emitsThrough(predicate<EtatTelechargement>(
              (e) => e.statut == StatutTelechargement.telecharge)),
        ),
      ]);
      await service.telecharger('p1', 'https://exemple.test/p1.mp3');
      await attendu;
    });
  });
}
