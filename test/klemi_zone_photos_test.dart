import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'package:klemi/Configuration/app_theme.dart';
import 'package:klemi/Widgets/klemi_zone_photos.dart';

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

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('klemi_photos_test_');
  });

  tearDown(() {
    dossier.deleteSync(recursive: true);
  });

  File png(int numero) {
    const octets = <int>[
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
    return File('${dossier.path}/page$numero.png')..writeAsBytesSync(octets);
  }

  Future<List<List<File>>> afficher(
    WidgetTester tester,
    _ImagePickerFactice picker,
  ) async {
    final changements = <List<File>>[];
    var photos = <File>[];
    await tester.binding.setSurfaceSize(const Size(402, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => KlemiZonePhotos(
              photos: photos,
              picker: picker,
              onChanged: (liste) {
                changements.add(liste);
                setState(() => photos = liste);
              },
            ),
          ),
        ),
      ),
    );
    return changements;
  }

  Future<void> importer(
    WidgetTester tester, {
    bool ajoutSuccessif = false,
  }) async {
    if (ajoutSuccessif) {
      await tester.tap(find.byIcon(Icons.add));
    } else {
      await tester.tap(find.text('Ajoute des photos de ton cours'));
    }
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Importer depuis la galerie'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'La galerie ajoute plusieurs images et leurs aperçus en deux imports',
    (tester) async {
      final picker = _ImagePickerFactice([
        [1, 2, 3].map((i) => XFile(png(i).path)).toList(),
        [4, 5].map((i) => XFile(png(i).path)).toList(),
      ]);
      final changements = await afficher(tester, picker);

      await importer(tester);
      expect(find.byType(Image), findsNWidgets(3));
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(changements.single.map((f) => f.path.split('/').last), [
        'page1.png',
        'page2.png',
        'page3.png',
      ]);

      await importer(tester, ajoutSuccessif: true);
      expect(find.byType(Image), findsNWidgets(5));
      expect(changements.last, hasLength(5));
      expect(find.textContaining('5 photos'), findsOneWidget);
    },
  );

  testWidgets('La suppression retire uniquement la vignette choisie', (
    tester,
  ) async {
    final picker = _ImagePickerFactice([
      [1, 2, 3].map((i) => XFile(png(i).path)).toList(),
    ]);
    final changements = await afficher(tester, picker);
    await importer(tester);

    await tester.tap(find.byIcon(Icons.close).at(1));
    await tester.pump();

    expect(find.byType(Image), findsNWidgets(2));
    expect(changements.last.map((f) => f.path.split('/').last), [
      'page1.png',
      'page3.png',
    ]);
  });

  testWidgets(
    'La réorganisation conserve toutes les images dans le nouvel ordre',
    (tester) async {
      final picker = _ImagePickerFactice([
        [1, 2, 3].map((i) => XFile(png(i).path)).toList(),
      ]);
      final changements = await afficher(tester, picker);
      await importer(tester);

      final depart = tester.getCenter(
        find.byType(LongPressDraggable<int>).at(0),
      );
      final arrivee = tester.getCenter(
        find.byType(LongPressDraggable<int>).at(2),
      );
      final geste = await tester.startGesture(depart);
      await tester.pump(const Duration(milliseconds: 600));
      await geste.moveTo(arrivee);
      await tester.pump();
      await geste.up();
      await tester.pump();

      expect(changements.last, hasLength(3));
      expect(changements.last.map((f) => f.path.split('/').last), [
        'page2.png',
        'page3.png',
        'page1.png',
      ]);
    },
  );

  testWidgets(
    'La sélection est limitée à dix images avec un message explicite',
    (tester) async {
      final picker = _ImagePickerFactice([
        List.generate(12, (i) => XFile(png(i + 1).path)),
      ]);
      final changements = await afficher(tester, picker);

      await importer(tester);
      expect(find.byType(Image), findsNWidgets(10));
      expect(changements.single, hasLength(10));
      expect(find.byIcon(Icons.add), findsNothing);
      expect(find.textContaining('limite : $kMaxPhotos'), findsOneWidget);
    },
  );
}
