import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:klemi/Configuration/api_client.dart';
import 'package:klemi/Models/feed_item.dart';
import 'package:klemi/Services/cours_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'chargerCours parse les groupes, enseignants, chapitres et progression',
    () async {
      final api = CoursApi(
        ApiClient(
          baseUrl: 'https://exemple.test/api',
          resoudreLangue: () => 'fr',
          resoudreToken: () async => 'tok',
          client: MockClient((request) async {
            expect(request.url.path, '/api/mobile/me/courses');
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': 'g1',
                    'matiere': 'Histoire 6e A',
                    'classe': 'Collège réel',
                    'enseignant': {
                      'id': 'teacher',
                      'pseudo': 'Prof Koné',
                      'nom': 'Prof',
                      'initiales': 'PK',
                      'etablissement': 'Collège réel',
                    },
                    'chapitres': [
                      {
                        'titre': 'Chapitre réel',
                        'contenus': [
                          {
                            'id': 'q1',
                            'type': 'quiz',
                            'titre': 'Quiz réel',
                            'langue': 'fr',
                            'matiere': 'Histoire',
                            'createdAt': '2026-12-06T10:00:00Z',
                            'fait': true,
                            'position': 0,
                          },
                        ],
                      },
                    ],
                  },
                ],
              }),
              200,
            );
          }),
        ),
      );

      final cours = await api.chargerCours();

      expect(cours.single.enseignant.pseudo, 'Prof Koné');
      expect(cours.single.total, 1);
      expect(cours.single.faits, 1);
      expect(
        cours.single.chapitres.single.contenus.single.type,
        TypeContenu.quiz,
      );
    },
  );
}
