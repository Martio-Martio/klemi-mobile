import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Models/feed_item.dart';
import '../Models/social.dart';
import '../Services/api_exception.dart';
import '../Services/explorer_api.dart';

const int _kCacheMaxTendances = 20;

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
  String? _niveau;
  String? _tri;

  Future<void> chargerAccueil({
    String? lang,
    String? langAudio,
    String? niveau,
    List<String>? matieres,
  }) async {
    _lang = lang;
    _langAudio = langAudio;
    _niveau = niveau;
    _q = null;
    _type = null;
    _matiere = null;
    _tri = null;
    final operation = ++_operation;
    _demarrer();
    try {
      final result = await _api.getExplore(
        lang: lang,
        langAudio: langAudio,
        niveau: niveau,
        matieres: matieres,
      );
      if (operation != _operation) return;
      createurs = result.createurs;
      contenus = result.tendances;
      curseurSuivant = null;
      enChargement = false;
      erreur = null;
      notifyListeners();
      unawaited(_ecrireCache(lang, langAudio, createurs, contenus));
    } on ApiException catch (e) {
      if (operation != _operation) return;
      final cache = await _lireCache(lang, langAudio);
      if (operation != _operation) return;
      if (cache != null) {
        createurs = cache.createurs;
        contenus = cache.tendances;
      }
      enChargement = false;
      erreur = e;
      notifyListeners();
    }
  }

  Future<void> rechercher({
    required String? lang,
    required String? langAudio,
    String? q,
    TypeContenu? type,
    String? matiere,
    String? niveau,
    String? tri,
    List<String>? matieresUtilisateur,
  }) async {
    final recherche = q?.trim();
    if ((recherche == null || recherche.isEmpty) &&
        type == null &&
        (matiere == null || matiere.isEmpty)) {
      return chargerAccueil(
        lang: lang,
        langAudio: langAudio,
        niveau: niveau,
        matieres: matieresUtilisateur,
      );
    }
    _lang = lang;
    _langAudio = langAudio;
    _q = recherche;
    _type = type;
    _matiere = matiere;
    _niveau = niveau;
    _tri = tri;
    final operation = ++_operation;
    _demarrer();
    try {
      final page = await _api.rechercher(
        q: _q,
        type: type,
        matiere: matiere,
        lang: lang,
        langAudio: langAudio,
        niveau: niveau,
        tri: tri,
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
        niveau: _niveau,
        tri: _tri,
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

  // ─── Cache offline (accueil tendances + créateurs) ────────────────────

  static String _cleCache(String? lang, String? langAudio) =>
      'explorerCache_${lang ?? '-'}_${langAudio ?? '-'}_v1';

  Future<void> _ecrireCache(
    String? lang,
    String? langAudio,
    List<Createur> createurs,
    List<ContenuResume> tendances,
  ) async {
    if (tendances.isEmpty && createurs.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = jsonEncode({
        'createurs': createurs.map((c) => c.enJson()).toList(),
        'tendances': tendances
            .take(_kCacheMaxTendances)
            .map((c) => c.enJson())
            .toList(),
      });
      await prefs.setString(_cleCache(lang, langAudio), brut);
    } catch (_) {
      // best-effort
    }
  }

  Future<ExplorerAccueil?> _lireCache(String? lang, String? langAudio) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(_cleCache(lang, langAudio));
      if (brut == null || brut.isEmpty) return null;
      final map = jsonDecode(brut) as Map<String, dynamic>;
      return ExplorerAccueil(
        createurs: ((map['createurs'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(CreateurJson.depuisJson)
            .toList(),
        tendances: ((map['tendances'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map((json) => ContenuResumeJson.depuisJson(json))
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }
}
