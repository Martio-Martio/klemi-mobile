import 'dart:io';

import 'package:path_provider/path_provider.dart';

class StockageLocal {
  final Future<List<Directory>> Function() _repertoires;

  StockageLocal({Future<List<Directory>> Function()? repertoires})
    : _repertoires = repertoires ?? _repertoiresApplication;

  Future<int> tailleOctets() async {
    var total = 0;
    for (final repertoire in await _repertoiresUniques()) {
      if (!await repertoire.exists()) continue;
      await for (final element in repertoire.list(
        recursive: true,
        followLinks: false,
      )) {
        if (element is File) {
          try {
            total += await element.length();
          } on FileSystemException {
            // Le fichier peut disparaître pendant la mesure.
          }
        }
      }
    }
    return total;
  }

  Future<int> vider() async {
    for (final repertoire in await _repertoiresUniques()) {
      if (!await repertoire.exists()) continue;
      await for (final element in repertoire.list(followLinks: false)) {
        try {
          await element.delete(recursive: true);
        } on FileSystemException {
          // Un fichier verrouillé reste compté par la mesure suivante.
        }
      }
    }
    return tailleOctets();
  }

  Future<List<Directory>> _repertoiresUniques() async {
    final vus = <String>{};
    return (await _repertoires())
        .where((repertoire) => vus.add(repertoire.absolute.path))
        .toList();
  }

  static Future<List<Directory>> _repertoiresApplication() async => [
    await getApplicationCacheDirectory(),
    await getTemporaryDirectory(),
  ];
}
