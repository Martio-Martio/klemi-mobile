import 'package:flutter/foundation.dart';

import '../Models/feed_item.dart';
import '../Models/social.dart';
import '../Services/api_exception.dart';
import '../Services/explorer_api.dart';

class ExplorerRepository extends ChangeNotifier {
  final ExplorerApi _api;
  ExplorerRepository({ExplorerApi? api}) : _api = api ?? ExplorerApi();

  List<Createur> createurs = const [];
  List<ContenuResume> contenus = const [];
  String? curseurSuivant;
  bool enChargement = false;
  bool chargementPlus = false;
  ApiException? erreur;

  int _operation = 0;
  String? _lang;
  String? _langAudio;
  String? _q;
  TypeContenu? _type;
  String? _matiere;

  Future<void> chargerAccueil({String? lang, String? langAudio}) async {
    _lang = lang;
    _langAudio = langAudio;
    _q = null;
    _type = null;
    _matiere = null;
    final operation = ++_operation;
    _demarrer();
    try {
      final result = await _api.getExplore(lang: lang, langAudio: langAudio);
      if (operation != _operation) return;
      createurs = result.createurs;
      contenus = result.tendances;
      curseurSuivant = null;
      enChargement = false;
      notifyListeners();
    } on ApiException catch (e) {
      _terminerEnErreur(operation, e);
    }
  }

  Future<void> rechercher({
    required String? lang,
    required String? langAudio,
    String? q,
    TypeContenu? type,
    String? matiere,
  }) async {
    final recherche = q?.trim();
    if ((recherche == null || recherche.isEmpty) &&
        type == null &&
        (matiere == null || matiere.isEmpty)) {
      return chargerAccueil(lang: lang, langAudio: langAudio);
    }
    _lang = lang;
    _langAudio = langAudio;
    _q = recherche;
    _type = type;
    _matiere = matiere;
    final operation = ++_operation;
    _demarrer();
    try {
      final page = await _api.rechercher(
        q: _q,
        type: type,
        matiere: matiere,
        lang: lang,
        langAudio: langAudio,
      );
      if (operation != _operation) return;
      createurs = const [];
      contenus = page.items;
      curseurSuivant = page.curseurSuivant;
      enChargement = false;
      notifyListeners();
    } on ApiException catch (e) {
      _terminerEnErreur(operation, e);
    }
  }

  Future<void> pageSuivante() async {
    final curseur = curseurSuivant;
    if (curseur == null || chargementPlus || enChargement) return;
    chargementPlus = true;
    erreur = null;
    notifyListeners();
    try {
      final page = await _api.rechercher(
        q: _q,
        type: _type,
        matiere: _matiere,
        cursor: curseur,
        lang: _lang,
        langAudio: _langAudio,
      );
      contenus = [...contenus, ...page.items];
      curseurSuivant = page.curseurSuivant;
    } on ApiException catch (e) {
      erreur = e;
    } finally {
      chargementPlus = false;
      notifyListeners();
    }
  }

  void _demarrer() {
    enChargement = true;
    erreur = null;
    curseurSuivant = null;
    notifyListeners();
  }

  void _terminerEnErreur(int operation, ApiException e) {
    if (operation != _operation) return;
    enChargement = false;
    erreur = e;
    notifyListeners();
  }
}
