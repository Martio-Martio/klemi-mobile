import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persistance par podcast de l'état « transcription affichée ou masquée ».
///
/// Par défaut la transcription est masquée — ça libère l'espace de la carte
/// pour les commandes audio. L'utilisateur active la transcription au cas par
/// cas via un bouton dans l'entête du bloc, et le choix est mémorisé entre
/// les sessions pour chaque `podcastId`.
class PreferencesTranscriptions {
  static const String _cle = 'podcastsTranscriptionAffichees_v1';

  Map<String, bool>? _cache;

  Future<Map<String, bool>> _charger() async {
    if (_cache != null) return _cache!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(_cle);
      if (brut == null || brut.isEmpty) {
        _cache = {};
        return _cache!;
      }
      final json = jsonDecode(brut) as Map<String, dynamic>;
      _cache = json.map((k, v) => MapEntry(k, v == true));
      return _cache!;
    } catch (_) {
      _cache = {};
      return _cache!;
    }
  }

  Future<bool> estAffichee(String podcastId) async {
    if (podcastId.isEmpty) return false;
    final map = await _charger();
    return map[podcastId] == true;
  }

  Future<void> definir(String podcastId, bool affichee) async {
    if (podcastId.isEmpty) return;
    final map = await _charger();
    if (affichee) {
      map[podcastId] = true;
    } else {
      map.remove(podcastId);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (map.isEmpty) {
        await prefs.remove(_cle);
      } else {
        await prefs.setString(_cle, jsonEncode(map));
      }
    } catch (_) {
      // best-effort
    }
  }
}
