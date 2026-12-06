import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Models/feed_item.dart';
import '../Services/api_exception.dart';
import '../Services/profile_api.dart';

class BibliothequeRepository extends ChangeNotifier {
  static const _cleCache = 'bibliothequeCacheV1';

  final ProfileApi _api;
  List<EntreeBiblio> entrees = const [];
  String? curseurSuivant;
  bool enChargement = false;
  bool chargementPlus = false;
  ApiException? erreur;
  bool _initialise = false;

  BibliothequeRepository({ProfileApi? api}) : _api = api ?? ProfileApi();

  static BibliothequeRepository? _instance;
  static BibliothequeRepository get instance =>
      _instance ??= BibliothequeRepository();
  static void brancher(BibliothequeRepository repository) =>
      _instance = repository;

  Future<void> amorcer() async {
    if (_initialise || enChargement) return;
    await _chargerPremierePage();
  }

  Future<void> rafraichir() => _chargerPremierePage();

  Future<void> _chargerPremierePage() async {
    if (enChargement) return;
    _initialise = true;
    enChargement = true;
    erreur = null;
    notifyListeners();
    try {
      final page = await _api.chargerBiblio();
      entrees = page.entrees;
      curseurSuivant = page.curseurSuivant;
      await _ecrireCache();
    } on ApiException catch (e) {
      if (entrees.isEmpty) entrees = await _lireCache();
      erreur = e;
    } finally {
      enChargement = false;
      notifyListeners();
    }
  }

  Future<void> pageSuivante() async {
    final cursor = curseurSuivant;
    if (cursor == null || enChargement || chargementPlus) return;
    chargementPlus = true;
    erreur = null;
    notifyListeners();
    try {
      final page = await _api.chargerBiblio(cursor: cursor);
      final ids = entrees.map((entree) => entree.item.id).toSet();
      entrees = [
        ...entrees,
        ...page.entrees.where((entree) => ids.add(entree.item.id)),
      ];
      curseurSuivant = page.curseurSuivant;
      await _ecrireCache();
    } on ApiException catch (e) {
      erreur = e;
    } finally {
      chargementPlus = false;
      notifyListeners();
    }
  }

  Future<void> vider() async {
    _initialise = false;
    entrees = const [];
    curseurSuivant = null;
    erreur = null;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_cleCache);
  }

  Future<void> _ecrireCache() async {
    final preferences = await SharedPreferences.getInstance();
    if (entrees.isEmpty) {
      await preferences.remove(_cleCache);
      return;
    }
    final brut = jsonEncode([
      for (final entree in entrees)
        {
          'savedAt': entree.sauvegardeLe?.toIso8601String(),
          'offlineAvailable': entree.disponibleHorsLigne,
          'item': feedItemVersJson(entree.item),
        },
    ]);
    await preferences.setString(_cleCache, brut);
  }

  Future<List<EntreeBiblio>> _lireCache() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final brut = preferences.getString(_cleCache);
      if (brut == null) return const [];
      return (jsonDecode(brut) as List).cast<Map<String, dynamic>>().map((
        json,
      ) {
        return EntreeBiblio(
          item: feedItemDepuisJson(json['item'] as Map<String, dynamic>),
          sauvegardeLe: json['savedAt'] is String
              ? DateTime.tryParse(json['savedAt'] as String)
              : null,
          disponibleHorsLigne: json['offlineAvailable'] as bool? ?? false,
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
