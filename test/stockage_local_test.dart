import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klemi/Services/stockage_local.dart';

void main() {
  test(
    'mesure les fichiers et vide uniquement les répertoires de cache fournis',
    () async {
      final racine = await Directory.systemTemp.createTemp(
        'klemi-stockage-test',
      );
      addTearDown(() => racine.delete(recursive: true));
      final cache = Directory('${racine.path}/cache')..createSync();
      final imbrique = Directory('${cache.path}/podcasts')..createSync();
      File('${cache.path}/feed.json').writeAsBytesSync(List.filled(1024, 1));
      File('${imbrique.path}/audio.mp3').writeAsBytesSync(List.filled(2048, 1));
      final stockage = StockageLocal(repertoires: () async => [cache]);

      expect(await stockage.tailleOctets(), 3072);
      expect(await stockage.vider(), 0);
      expect(cache.existsSync(), isTrue);
      expect(cache.listSync(), isEmpty);
    },
  );
}
