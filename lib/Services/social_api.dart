import '../Configuration/api_client.dart';
import '../Models/feed_item.dart';
import '../Models/social.dart';

/// Wrapper des 5 modules sociaux côté API (`creators`, `follows`,
/// `content-likes`, `content-comments`, `push-notifications`) + le centre de
/// notifications. On regroupe tout dans une seule façade pour simplifier
/// l'injection côté UI.

/// Résultat paginé de `GET /mobile/content/:type/:id/comments`.
class PageCommentaires {
  final List<Commentaire> commentaires;
  final String? curseurSuivant;
  final int total;
  const PageCommentaires({
    required this.commentaires,
    required this.curseurSuivant,
    required this.total,
  });
}

/// Résultat paginé de `GET /mobile/me/notifications`.
class PageNotifications {
  final List<NotificationApp> notifications;
  final String? curseurSuivant;
  final int nonLues;
  const PageNotifications({
    required this.notifications,
    required this.curseurSuivant,
    required this.nonLues,
  });
}

/// Profil créateur et état de suivi — sortie de `GET /mobile/creators/:id`.
class CreateurAvecContenus {
  final Createur createur;
  final bool suivi;
  const CreateurAvecContenus({required this.createur, required this.suivi});
}

class PageSuivis {
  final Set<String> ids;
  final List<Createur> createurs;
  final String? curseurSuivant;
  const PageSuivis({
    required this.ids,
    required this.createurs,
    required this.curseurSuivant,
  });
}

class PageContenusCreateur {
  final List<ContenuResume> items;
  final String? curseurSuivant;
  const PageContenusCreateur({
    required this.items,
    required this.curseurSuivant,
  });
}

class SocialApi {
  final ApiClient _client;

  SocialApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  // ─── Creators ──────────────────────────────────────────────────────────

  Future<CreateurAvecContenus> getCreator(String id) async {
    final reponse =
        await _client.get('/mobile/creators/$id') as Map<String, dynamic>;
    return CreateurAvecContenus(
      createur: CreateurJson.depuisJson(reponse),
      suivi: reponse['suivi'] as bool? ?? false,
    );
  }

  Future<PageContenusCreateur> getCreatorContenus(
    String id, {
    String? type,
    String? cursor,
    int limit = 20,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/creators/$id/contents',
              query: {'type': ?type, 'cursor': ?cursor, 'limit': limit},
            )
            as Map<String, dynamic>;
    final items = ((reponse['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map((json) => ContenuResumeJson.depuisJson(json, createurId: id))
        .toList();
    return PageContenusCreateur(
      items: items,
      curseurSuivant: reponse['nextCursor'] as String?,
    );
  }

  // ─── Follows ───────────────────────────────────────────────────────────

  Future<void> follow(String creatorId) =>
      _client.post('/mobile/follows/$creatorId');

  Future<void> unfollow(String creatorId) =>
      _client.delete('/mobile/follows/$creatorId');

  /// Retourne les IDs des créateurs suivis par l'utilisateur courant.
  /// Pratique pour synchroniser `AppState.suivis` au startup.
  Future<PageSuivis> getFollowingPage({String? cursor}) async {
    final reponse =
        await _client.get('/mobile/me/following', query: {'cursor': ?cursor})
            as Map<String, dynamic>;
    final items = (reponse['items'] as List?) ?? const [];
    return PageSuivis(
      createurs: items
          .cast<Map<String, dynamic>>()
          .map(
            (json) => Createur(
              id: json['userId'] as String? ?? '',
              pseudo: json['pseudo'] as String? ?? '',
              nom: json['pseudo'] as String? ?? '',
              etablissement: '',
              initiales: json['initiales'] as String? ?? '',
              abonnes: 0,
              contenus: 0,
              bio: '',
            ),
          )
          .toList(),
      ids: items
          .cast<Map<String, dynamic>>()
          .map((e) => (e['userId'] ?? '') as String)
          .where((s) => s.isNotEmpty)
          .toSet(),
      curseurSuivant: reponse['nextCursor'] as String?,
    );
  }

  Future<Set<String>> getFollowing({String? cursor}) async =>
      (await getFollowingPage(cursor: cursor)).ids;

  // ─── Content-likes ─────────────────────────────────────────────────────

  Future<void> likeItem(String contentId) =>
      _client.post('/mobile/feed/$contentId/like');

  Future<void> unlikeItem(String contentId) =>
      _client.delete('/mobile/feed/$contentId/like');

  // ─── Content-comments ──────────────────────────────────────────────────

  Future<PageCommentaires> listComments(
    String contentId, {
    required TypeContenu type,
    String? cursor,
    int limit = 20,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/content/${type.name}/$contentId/comments',
              query: {'limit': limit, 'cursor': ?cursor},
            )
            as Map<String, dynamic>;
    final items = ((reponse['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(Commentaire.depuisJson)
        .toList();
    return PageCommentaires(
      commentaires: items,
      curseurSuivant: reponse['nextCursor'] as String?,
      total: (reponse['total'] as num?)?.toInt() ?? items.length,
    );
  }

  Future<Commentaire> postComment(
    String contentId,
    String texte, {
    required TypeContenu type,
    String? parentId,
  }) async {
    final reponse =
        await _client.post(
              '/mobile/content/${type.name}/$contentId/comments',
              body: {'texte': texte, 'parentId': ?parentId},
            )
            as Map<String, dynamic>;
    return Commentaire.depuisJson(reponse);
  }

  Future<void> deleteComment(String commentId) =>
      _client.delete('/mobile/comments/$commentId');

  Future<void> likeComment(String commentId) =>
      _client.post('/mobile/comments/$commentId/like');

  Future<void> unlikeComment(String commentId) =>
      _client.delete('/mobile/comments/$commentId/like');

  Future<PageCommentaires> listReplies(
    String parentId, {
    String? cursor,
    int limit = 20,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/comments/$parentId/replies',
              query: {'limit': limit, 'cursor': ?cursor},
            )
            as Map<String, dynamic>;
    final items = ((reponse['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(Commentaire.depuisJson)
        .toList();
    return PageCommentaires(
      commentaires: items,
      curseurSuivant: reponse['nextCursor'] as String?,
      total: (reponse['total'] as num?)?.toInt() ?? items.length,
    );
  }

  // ─── Notifications ─────────────────────────────────────────────────────

  Future<PageNotifications> listNotifications({
    String? cursor,
    int limit = 30,
  }) async {
    final reponse =
        await _client.get(
              '/mobile/me/notifications',
              query: {'limit': limit, 'cursor': ?cursor},
            )
            as Map<String, dynamic>;
    final items = ((reponse['items'] as List?) ?? const [])
        .cast<Map<String, dynamic>>()
        .map(NotificationApp.depuisJson)
        .toList();
    return PageNotifications(
      notifications: items,
      curseurSuivant: reponse['nextCursor'] as String?,
      nonLues: (reponse['nonLues'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> markNotificationRead(String id) =>
      _client.patch('/mobile/me/notifications/$id/read');

  Future<int> countUnread() async {
    final reponse = await _client.get('/mobile/me/notifications/unread-count');
    if (reponse is Map<String, dynamic>) {
      return (reponse['count'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  // ─── Push notifications ────────────────────────────────────────────────

  Future<void> registerPushToken({
    required String token,
    required String platform,
  }) => _client.post(
    '/mobile/me/push-token',
    body: {'token': token, 'platform': platform},
  );

  Future<void> unregisterPushToken(String token) =>
      _client.delete('/mobile/me/push-token', body: {'token': token});
}
