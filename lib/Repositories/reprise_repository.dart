import 'package:flutter/foundation.dart';

import '../Configuration/api_client.dart';
import '../Models/social.dart';
import '../Services/api_exception.dart';
import '../Services/historique_consultation.dart';

/// Section « Reprendre » de l'onglet Explorer.
///
/// Tente d'abord l'endpoint backend `/mobile/me/resume` (qui doit renvoyer
/// les contenus en cours triés par date d'accès). S'il n'existe pas encore
/// (404) ou échoue, bascule sur l'[HistoriqueConsultation] local (SharedPrefs)
/// comme stopgap. `enModeLocal` permet à l'UI d'indiquer la source.
class RepriseRepository extends ChangeNotifier {
  final ApiClient _client;
  final HistoriqueConsultation _historique;
  RepriseRepository({ApiClient? client, HistoriqueConsultation? historique})
      : _client = client ?? ApiClient.instance,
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
      final reponse =
          await _client.get('/mobile/me/resume', query: {'limit': max})
              as Map<String, dynamic>;
      final liste = ((reponse['items'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map((json) => ContenuResumeJson.depuisJson(json))
          .toList();
      items = liste;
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
