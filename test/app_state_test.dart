import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klemi/Configuration/langues.dart';
import 'package:klemi/Providers/app_state.dart';
import 'package:klemi/Services/profile_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('le profil démarre non chargé avec des valeurs neutres', () {
    final etat = AppState();

    expect(etat.profilCharge, isFalse);
    expect(etat.points, 0);
    expect(etat.serieJours, 0);
    expect(etat.niveau, 0);
    expect(etat.nomNiveau, isEmpty);
    expect(etat.pointsNiveauSuivant, 0);
    expect(etat.quotasGeneration, isEmpty);
    expect(etat.forfait, isEmpty);
    expect(etat.nom, isEmpty);
    expect(etat.telephone, isEmpty);
    expect(etat.initiales, isEmpty);
    expect(etat.classe, isEmpty);
    expect(etat.etablissement, isEmpty);
    expect(etat.suivis, isEmpty);
    expect(etat.stockageHorsLigneMo, 0);
    expect(etat.bonnesReponsesSerie, 0);
    expect(etat.questionsSerie, 0);
  });

  test(
    'la déconnexion vide toutes les données utilisateur en mémoire',
    () async {
      const canal = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, (_) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, null),
      );
      final etat = AppState();
      etat.definirDepuisProfil(
        const ProfilUtilisateur(
          profil: {'nom': 'Utilisateur privé', 'phone': '+223000'},
          progression: {'points': 80, 'serieJours': 4, 'niveau': 2},
          forfait: {'code': 'PREMIUM'},
          preferences: {},
        ),
      );
      etat.definirSuivis({'createur-prive'});
      etat.definirNotificationsNonLues(3);
      etat.stockageHorsLigneMo = 25;

      await etat.deconnecter();

      expect(etat.profilCharge, isFalse);
      expect(etat.nom, isEmpty);
      expect(etat.telephone, isEmpty);
      expect(etat.points, 0);
      expect(etat.serieJours, 0);
      expect(etat.niveau, 0);
      expect(etat.forfait, isEmpty);
      expect(etat.quotasGeneration, isEmpty);
      expect(etat.suivis, isEmpty);
      expect(etat.notificationsNonLues, 0);
      expect(etat.stockageHorsLigneMo, 0);
    },
  );

  test(
    'definirDepuisProfil marque le profil chargé et expose ses identités',
    () {
      final etat = AppState();

      etat.definirDepuisProfil(
        const ProfilUtilisateur(
          profil: {
            'nom': 'Fatou Diarra',
            'phone': '+223 70 00 00 00',
            'classe': 'Terminale D',
            'etablissement': 'Lycée réel',
          },
          progression: {},
          forfait: {'code': 'STUDENT'},
          preferences: {},
        ),
      );

      expect(etat.profilCharge, isTrue);
      expect(etat.nom, 'Fatou Diarra');
      expect(etat.telephone, '+223 70 00 00 00');
      expect(etat.initiales, 'FD');
      expect(etat.classe, 'Terminale D');
      expect(etat.etablissement, 'Lycée réel');
    },
  );

  test('le profil synchronise le chip avec la langue de lecture', () {
    final etat = AppState();

    etat.definirDepuisProfil(
      const ProfilUtilisateur(
        profil: {'langue': 'en'},
        progression: {},
        forfait: {},
        preferences: {},
      ),
    );

    expect(etat.langue.id, 'en');
    expect(etat.langueInterface.id, 'en');
  });

  test('le profil préserve une langue locale affichée sur le chip', () async {
    final etat = AppState();
    await etat.choisirLangue(
      languesDisponibles.firstWhere((langue) => langue.id == 'bm'),
    );

    etat.definirDepuisProfil(
      const ProfilUtilisateur(
        profil: {'langue': 'en'},
        progression: {},
        forfait: {},
        preferences: {},
      ),
    );

    expect(etat.langue.id, 'en');
    expect(etat.langueInterface.id, 'bm');
    expect(etat.langueAudio.id, 'bm');
  });
}
