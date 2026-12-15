import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class HistoriqueRecherche {
  static const String _cle = 'explorerSearchHistoryV1';
  static const int _max = 5;

  Future<List<String>> lire() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(_cle);
      if (brut == null || brut.isEmpty) return const [];
      final liste = jsonDecode(brut) as List;
      return liste.cast<String>();
    } catch (_) {
      return const [];
    }
  }

  Future<void> ajouter(String q) async {
    final valeur = q.trim();
    if (valeur.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final actuel = await lire();
      final nouveau = <String>[
        valeur,
        ...actuel.where((x) => x.toLowerCase() != valeur.toLowerCase()),
      ].take(_max).toList();
      await prefs.setString(_cle, jsonEncode(nouveau));
    } catch (_) {
      // best-effort
    }
  }

  Future<void> vider() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cle);
    } catch (_) {}
  }
}
