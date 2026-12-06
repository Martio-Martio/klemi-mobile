import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Models/social.dart';
import 'package:klemi/Services/api_exception.dart';
import 'package:klemi/Services/social_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ApiClient clientAvec(http.Response Function(http.BaseRequest) handler) {
    final mock = MockClient((req) async => handler(req));
    return ApiClient(
      baseUrl: 'https://exemple.test/api',
      resoudreLangue: () => 'fr',
      resoudreToken: () async => 'tok',
      client: mock,
    );
  }

  group('SocialApi — creators & follows', () {
    test('getCreator parse le DTO créateur plat avec suivi', () async {
      final api = SocialApi(
        clientAvec((r) {
          expect(r.url.path, '/api/mobile/creators/c-1');
          return http.Response(
            jsonEncode({
              'id': 'c-1',
              'pseudo': 'Prof Koné',
              'nom': 'Prof',
              'etablissement': 'Lycée réel',
              'initiales': 'PK',
              'abonnes': 1250,
              'contenus': 42,
              'suivi': true,
            }),
            200,
          );
        }),
      );
      final res = await api.getCreator('c-1');
      expect(res.createur.id, 'c-1');
      expect(res.createur.abonnes, 1250);
      expect(res.suivi, isTrue);
    });

    test('getCreatorContenus parse langue, createdAt et nextCursor', () async {
      final api = SocialApi(
        clientAvec((r) {
          expect(r.url.path, '/api/mobile/creators/c-1/contents');
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': 'q-1',
                  'type': 'quiz',
                  'titre': 'Tombouctou',
                  'langue': 'fr',
                  'createdAt': '2026-11-15T08:00:00Z',
                },
              ],
              'nextCursor': 'curseur-2',
            }),
            200,
          );
        }),
      );
      final page = await api.getCreatorContenus('c-1');
      expect(page.items.single.createurId, 'c-1');
      expect(page.items.single.meta, 'Quiz · FR');
      expect(page.items.single.publieLe, DateTime.utc(2026, 11, 15, 8));
      expect(page.curseurSuivant, 'curseur-2');
    });

    test('follow/unfollow envoient les bonnes méthodes HTTP', () async {
      final appels = <String>[];
      final api = SocialApi(
        clientAvec((r) {
          appels.add('${r.method} ${r.url.path}');
          return http.Response('', 204);
        }),
      );
      await api.follow('c-1');
      await api.unfollow('c-1');
      expect(appels, [
        'POST /api/mobile/follows/c-1',
        'DELETE /api/mobile/follows/c-1',
      ]);
    });

    test('getFollowing parse le set d\'IDs', () async {
      final api = SocialApi(
        clientAvec((_) {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'userId': 'c-1',
                  'pseudo': 'A',
                  'initiales': 'A',
                  'since': '2026-01-01T00:00:00Z',
                },
                {
                  'userId': 'c-2',
                  'pseudo': 'B',
                  'initiales': 'B',
                  'since': '2026-01-01T00:00:00Z',
                },
                {
                  'userId': 'c-3',
                  'pseudo': 'C',
                  'initiales': 'C',
                  'since': '2026-01-01T00:00:00Z',
                },
              ],
            }),
            200,
          );
        }),
      );
      final ids = await api.getFollowing();
      expect(ids, {'c-1', 'c-2', 'c-3'});
    });
  });

  group('SocialApi — likes & comments', () {
    test(
      'likeItem/unlikeItem envoient POST/DELETE sur le bon chemin',
      () async {
        final appels = <String>[];
        final api = SocialApi(
          clientAvec((r) {
            appels.add('${r.method} ${r.url.path}');
            return http.Response('', 204);
          }),
        );
        await api.likeItem('q-1');
        await api.unlikeItem('q-1');
        expect(appels, [
          'POST /api/mobile/feed/q-1/like',
          'DELETE /api/mobile/feed/q-1/like',
        ]);
      },
    );

    test('listComments parse le DTO réel avec total et pagination', () async {
      final api = SocialApi(
        clientAvec((r) {
          expect(r.url.path, '/api/mobile/content/fiche/q-1/comments');
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': 'c1',
                  'contentType': 'fiche',
                  'contentId': 'q-1',
                  'userId': 'u-1',
                  'pseudo': 'Awa Diarra',
                  'initiales': 'AD',
                  'texte': 'Bravo',
                  'parentId': null,
                  'createdAt': '2026-12-06T10:00:00Z',
                },
              ],
              'nextCursor': 'cur-2',
              'total': 42,
            }),
            200,
          );
        }),
      );
      final page = await api.listComments('q-1', type: TypeContenu.fiche);
      expect(page.commentaires.single.auteur, 'Awa Diarra');
      expect(page.commentaires.single.createdAt, DateTime.utc(2026, 12, 6, 10));
      expect(page.total, 42);
      expect(page.curseurSuivant, 'cur-2');
    });

    test('postComment envoie texte + éventuel parentId', () async {
      late http.Request req;
      final api = SocialApi(
        clientAvec((r) {
          req = r as http.Request;
          return http.Response(
            jsonEncode({
              'id': 'c-new',
              'contentType': 'quiz',
              'contentId': 'q-1',
              'userId': 'u-me',
              'pseudo': 'Moi',
              'initiales': 'M',
              'texte': 'Super',
              'parentId': 'c-root',
              'createdAt': '2026-12-06T10:00:00Z',
            }),
            201,
          );
        }),
      );
      final c = await api.postComment(
        'q-1',
        'Super',
        type: TypeContenu.quiz,
        parentId: 'c-root',
      );
      expect(req.url.path, '/api/mobile/content/quiz/q-1/comments');
      expect(jsonDecode(req.body), {'texte': 'Super', 'parentId': 'c-root'});
      expect(c.id, 'c-new');
      expect(c.auteur, 'Moi');
    });
  });

  group('SocialApi — notifications & push', () {
    test('listNotifications parse items + nonLues', () async {
      final api = SocialApi(
        clientAvec((_) {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': 'n1',
                  'type': 'NEW_CONTENT_FROM_FOLLOWED_CREATOR',
                  'titre': 'Nouveau contenu',
                  'detail': 'Prof Koné vient de publier.',
                  'createdAt': '2026-12-06T10:00:00Z',
                  'isRead': false,
                },
                {
                  'id': 'n2',
                  'type': 'STREAK_REMINDER',
                  'titre': 'Garde ta série !',
                  'detail': 'Encore un quiz avant minuit.',
                  'createdAt': '2026-12-06T08:00:00Z',
                  'lue': true,
                },
              ],
              'nextCursor': null,
              'nonLues': 1,
            }),
            200,
          );
        }),
      );
      final page = await api.listNotifications();
      expect(page.notifications.length, 2);
      expect(page.nonLues, 1);
      expect(page.notifications[0].type, TypeNotification.nouveauContenu);
      expect(page.notifications[1].type, TypeNotification.streak);
      expect(page.notifications[0].lue, isFalse);
      expect(page.notifications[1].lue, isTrue);
    });

    test('markNotificationRead PATCH sur le bon chemin', () async {
      late http.Request req;
      final api = SocialApi(
        clientAvec((r) {
          req = r as http.Request;
          return http.Response('', 204);
        }),
      );
      await api.markNotificationRead('n-1');
      expect(req.method, 'PATCH');
      expect(req.url.path, '/api/mobile/me/notifications/n-1/read');
    });

    test('registerPushToken envoie token + platform', () async {
      late http.Request req;
      final api = SocialApi(
        clientAvec((r) {
          req = r as http.Request;
          return http.Response('{}', 200);
        }),
      );
      await api.registerPushToken(token: 'fcm-xyz', platform: 'ios');
      expect(req.url.path, '/api/mobile/me/push-token');
      expect(jsonDecode(req.body), {'token': 'fcm-xyz', 'platform': 'ios'});
    });

    test('unregisterPushToken DELETE avec body token', () async {
      late http.Request req;
      final api = SocialApi(
        clientAvec((r) {
          req = r as http.Request;
          return http.Response('', 204);
        }),
      );
      await api.unregisterPushToken('fcm-xyz');
      expect(req.method, 'DELETE');
      expect(jsonDecode(req.body), {'token': 'fcm-xyz'});
    });
  });

  group('SocialApi — erreurs', () {
    test('listComments propagate ApiException sur 500', () async {
      final api = SocialApi(
        clientAvec((_) {
          return http.Response(
            jsonEncode({'statusCode': 500, 'message': 'boom'}),
            500,
          );
        }),
      );
      await expectLater(
        () => api.listComments('q-1', type: TypeContenu.quiz),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });
  });
}
