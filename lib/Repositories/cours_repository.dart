import 'package:flutter/foundation.dart';

import '../Models/social.dart';
import '../Services/api_exception.dart';
import '../Services/cours_api.dart';

class CoursRepository extends ChangeNotifier {
  final CoursApi _api;
  CoursRepository({CoursApi? api}) : _api = api ?? CoursApi();

  List<Cours> cours = const [];
  bool enChargement = false;
  ApiException? erreur;

  Future<void> charger() async {
    if (enChargement) return;
    enChargement = true;
    erreur = null;
    notifyListeners();
    try {
      cours = await _api.chargerCours();
    } on ApiException catch (e) {
      erreur = e;
    } finally {
      enChargement = false;
      notifyListeners();
    }
  }
}
