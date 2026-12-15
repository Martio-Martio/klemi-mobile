import '../Configuration/api_client.dart';
import '../Models/feed_item.dart';
import 'api_exception.dart';

/// Client HTTP pour la génération automatique du titre d'un contenu en cours
/// de création (quiz, fiche, podcast). Utilisé par la preview du bloc
/// « Titre » dans `CreerPage` quand la source est du texte brut : si l'appel
/// IA échoue (réseau, 5xx), retourne `null` et l'UI reste en mode manuel.
class MobileTitlesApi {
  final ApiClient _client;
  MobileTitlesApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  Future<String?> suggerer({
    required TypeContenu type,
    required String contenu,
    String? langue,
  }) async {
    final texte = contenu.trim();
    if (texte.isEmpty) return null;
    try {
      final reponse = await _client.post(
        '/mobile/titles/suggest',
        body: {
          'type': type.name,
          'contenu': texte,
          if (langue != null && langue.isNotEmpty) 'langue': langue,
        },
      ) as Map<String, dynamic>;
      final titre = reponse['titre'] as String?;
      if (titre == null || titre.trim().isEmpty) return null;
      return titre.trim();
    } on ApiException {
      return null;
    }
  }
}
