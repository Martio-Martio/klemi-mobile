import 'package:flutter/foundation.dart';

import '../Models/social.dart';
import '../Services/api_exception.dart';
import '../Services/historique_consultation.dart';
import '../Services/mobile_resume_api.dart';

/// Section « Reprendre » de l'onglet Explorer.
///
/// Préfère l'endpoint backend `/mobile/me/resume` ; bascule sur
/// l'[HistoriqueConsultation] local (SharedPrefs) si le serveur renvoie 404
/// (déploiement progressif) ou échoue. `enModeLocal` permet à l'UI d'indiquer
/// la source.
class RepriseRepository extends ChangeNotifier {
  final MobileResumeApi _api;
  final HistoriqueConsultation _historique;
  RepriseRepository({MobileResumeApi? api, HistoriqueConsultation? historique})
      : _api = api ?? MobileResumeApi(),
        _historique = historique ?? HistoriqueConsultation();

  List<ContenuResume> items = const [];
  bool enChargement = false;
  bool enModeLocal = false;
  ApiException? erreur;

  Future<void> charger({int max = 10}) async {
    enChargement = true;
    erreur = null;
    notifyListeners();
    try {
      items = await _api.lister(limit: max);
      enModeLocal = false;
    } on ApiException catch (e) {
      // 404 = endpoint pas encore livré backend → fallback local silencieux.
      // Autres erreurs = fallback local mais on expose l'erreur pour debug.
      items = await _historique.lire(max: max);
      enModeLocal = true;
      if (e.statusCode != 404) erreur = e;
    }
    enChargement = false;
    notifyListeners();
  }
}
