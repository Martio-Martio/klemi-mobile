import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../Models/social.dart';

/// Stopgap client pour la section « Reprendre » tant que l'endpoint
/// backend `/mobile/me/resume` n'existe pas. Stocke les N derniers
/// contenus ouverts via `AppShell._ouvrirDansFeed`, dédupliqués, avec
/// le plus récent en tête.
class HistoriqueConsultation {
  static const String _cle = 'historiqueConsultationV1';
  static const int _max = 10;

  Future<List<ContenuResume>> lire({int? max}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(_cle);
      if (brut == null || brut.isEmpty) return const [];
      final liste = jsonDecode(brut) as List;
      final items = liste
          .cast<Map<String, dynamic>>()
          .map((json) => ContenuResumeJson.depuisJson(json))
          .toList();
      return max == null ? items : items.take(max).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> noter(ContenuResume contenu) async {
    if (contenu.id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final actuels = await lire();
      final nouveau = <ContenuResume>[
        contenu,
        ...actuels.where((c) => c.id != contenu.id),
      ].take(_max).toList();
      await prefs.setString(
        _cle,
        jsonEncode(nouveau.map((c) => c.enJson()).toList()),
      );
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
