import '../Configuration/api_client.dart';
import '../Models/social.dart';

class CoursApi {
  final ApiClient _client;
  CoursApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  Future<List<Cours>> chargerCours() async {
    final reponse =
        await _client.get('/mobile/me/courses') as Map<String, dynamic>;
    return ((reponse['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(Cours.depuisJson)
        .toList();
  }
}
