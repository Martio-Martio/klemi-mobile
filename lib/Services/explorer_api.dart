import '../Configuration/api_client.dart';
import '../Models/feed_item.dart';
import '../Models/social.dart';

class ExplorerAccueil {
  final List<Createur> createurs;
  final List<ContenuResume> tendances;
  const ExplorerAccueil({required this.createurs, required this.tendances});
}

class PageExplorer {
  final List<ContenuResume> items;
  final String? curseurSuivant;
  const PageExplorer({required this.items, required this.curseurSuivant});
}

class ExplorerApi {
  final ApiClient _client;
  ExplorerApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  Future<ExplorerAccueil> getExplore({
    String? lang,
    String? langAudio,
    String? niveau,
    List<String>? matieres,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/explore',
              query: {
                'lang': ?lang,
                'langAudio': ?langAudio,
                'niveau': ?niveau,
                'matieres': ?(matieres != null && matieres.isNotEmpty
                    ? matieres.join(',')
                    : null),
              },
            )
            as Map<String, dynamic>;
    return ExplorerAccueil(
      createurs: ((reponse['createurs'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(CreateurJson.depuisJson)
          .toList(),
      tendances: _contenus(reponse['tendances']),
    );
  }

  Future<PageExplorer> rechercher({
    String? q,
    TypeContenu? type,
    String? matiere,
    String? cursor,
    int limit = 20,
    String? lang,
    String? langAudio,
    String? niveau,
    String? tri,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/explore/contents',
              query: {
                'q': ?q,
                'type': ?type?.name,
                'matiere': ?matiere,
                'cursor': ?cursor,
                'limit': limit,
                'lang': ?lang,
                'langAudio': ?langAudio,
                'niveau': ?niveau,
                'tri': ?tri,
              },
            )
            as Map<String, dynamic>;
    return PageExplorer(
      items: _contenus(reponse['items']),
      curseurSuivant: reponse['nextCursor'] as String?,
    );
  }

  List<ContenuResume> _contenus(dynamic brut) => ((brut as List?) ?? const [])
      .cast<Map<String, dynamic>>()
      .map((json) => ContenuResumeJson.depuisJson(json))
      .toList();
}
