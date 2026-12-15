import '../Configuration/api_client.dart';
import '../Models/feed_item.dart';
import '../Models/social.dart';
import 'api_exception.dart';

/// Client HTTP pour la section « Reprendre ».
///
/// `POST /mobile/me/views` est envoyé (silencieusement, best-effort) chaque
/// fois que l'utilisateur ouvre un contenu via `AppShell._ouvrirDansFeed`.
/// `GET /mobile/me/resume` est lu par [RepriseRepository].
class MobileResumeApi {
  final ApiClient _client;
  MobileResumeApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  Future<void> enregistrerVue({
    required TypeContenu type,
    required String contenuId,
  }) async {
    if (contenuId.isEmpty) return;
    try {
      await _client.post('/mobile/me/views', body: {
        'contentType': type.name,
        'contentId': contenuId,
      });
    } on ApiException {
      // best-effort — l'historique local sert déjà de stopgap côté client.
    }
  }

  Future<List<ContenuResume>> lister({int limit = 10}) async {
    final reponse =
        await _client.get('/mobile/me/resume', query: {'limit': limit})
            as Map<String, dynamic>;
    final items = (reponse['items'] as List?) ?? const [];
    return items
        .cast<Map<String, dynamic>>()
        .map((json) => ContenuResumeJson.depuisJson(json))
        .toList();
  }
}
