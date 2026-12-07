import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// État du téléchargement d'un podcast — exposé par
/// [TelechargementsPodcast.suivre] pour piloter la barre de progression.
enum StatutTelechargement { aucun, enCours, telecharge, erreur, annule }

class EtatTelechargement {
  final StatutTelechargement statut;
  final int octetsRecus;
  final int octetsTotal;
  final String? message;
  final String? cheminLocal;

  const EtatTelechargement({
    this.statut = StatutTelechargement.aucun,
    this.octetsRecus = 0,
    this.octetsTotal = 0,
    this.message,
    this.cheminLocal,
  });

  double get progression =>
      octetsTotal > 0 ? (octetsRecus / octetsTotal).clamp(0.0, 1.0) : 0.0;

  bool get enCours => statut == StatutTelechargement.enCours;
  bool get termine => statut == StatutTelechargement.telecharge;
  bool get indetermine => enCours && octetsTotal <= 0;
}

/// Service de téléchargement d'audio de podcast pour lecture hors ligne.
///
/// Stocke les fichiers dans `getApplicationDocumentsDirectory()/podcasts/`
/// et mémorise l'index `id → chemin relatif` dans [SharedPreferences], de
/// sorte que les podcasts téléchargés restent disponibles entre deux
/// lancements de l'app. Les flux de progression émis par [suivre] sont
/// consommés par la carte podcast pour afficher un anneau animé.
class TelechargementsPodcast {
  static const _cle = 'telechargementsPodcast_v1';

  final http.Client _client;
  final Connectivity _connectivity;
  final Future<Directory> Function() _repertoire;
  final Future<bool> Function({required bool wifiSeulement})? _reseauTest;

  final Map<String, String> _chemins = {};
  final Map<String, StreamController<EtatTelechargement>> _controleurs = {};
  final Map<String, EtatTelechargement> _etats = {};
  final Map<String, StreamSubscription<List<int>>> _abonnements = {};
  final Map<String, IOSink> _flux = {};
  final Map<String, Completer<void>> _completeurs = {};
  bool _charge = false;

  TelechargementsPodcast({
    http.Client? client,
    Connectivity? connectivity,
    Future<Directory> Function()? repertoire,
    Future<bool> Function({required bool wifiSeulement})? reseauAutorise,
  }) : _client = client ?? http.Client(),
       _connectivity = connectivity ?? Connectivity(),
       _repertoire = repertoire ?? _repertoireParDefaut,
       _reseauTest = reseauAutorise;

  static TelechargementsPodcast? _instance;
  static TelechargementsPodcast get instance =>
      _instance ??= TelechargementsPodcast();
  static void brancher(TelechargementsPodcast t) => _instance = t;

  static Future<Directory> _repertoireParDefaut() async {
    final base = await getApplicationDocumentsDirectory();
    final dossier = Directory(p.join(base.path, 'podcasts'));
    if (!await dossier.exists()) await dossier.create(recursive: true);
    return dossier;
  }

  /// Retourne le chemin absolu du fichier audio local si le podcast a déjà
  /// été téléchargé — sinon `null`. Le lecteur l'utilise pour appeler
  /// `setFilePath` au lieu de `setUrl`.
  Future<String?> cheminLocal(String id) async {
    await _chargerSiNecessaire();
    return _chemins[id];
  }

  /// Vue synchrone des ids de podcasts téléchargés localement. Repose sur
  /// l'index déjà chargé via [cheminLocal] (ou le warm-up `main.dart`) ;
  /// retourne un ensemble vide tant que l'index n'est pas initialisé.
  Set<String> get idsTelechargesSync => _chemins.keys.toSet();

  /// État synchrone connu — utile pour initialiser un widget sans attendre
  /// le premier événement du stream.
  EtatTelechargement etat(String id) {
    final actuel = _etats[id];
    if (actuel != null) return actuel;
    final chemin = _chemins[id];
    if (chemin != null) {
      return EtatTelechargement(
        statut: StatutTelechargement.telecharge,
        cheminLocal: chemin,
      );
    }
    return const EtatTelechargement();
  }

  /// Flux d'états successifs pour un podcast. Multi-abonnés : on peut y
  /// brancher plusieurs cartes ou un écran « Mes téléchargements ».
  Stream<EtatTelechargement> suivre(String id) {
    final c = _controleurs.putIfAbsent(
      id,
      () => StreamController<EtatTelechargement>.broadcast(),
    );
    return c.stream;
  }

  /// Lance le téléchargement si le podcast n'est pas déjà local. Honore la
  /// préférence Wi-Fi uniquement : si l'utilisateur est en data et que
  /// [wifiSeulement] est vrai, l'état bascule en erreur sans consommer le
  /// réseau mobile. Reprise automatique si un `.part` existe déjà
  /// (header `Range`) ; retombe sur un DL complet si le serveur ne
  /// supporte pas la reprise. Annulable via [annuler].
  Future<void> telecharger(
    String id,
    String url, {
    bool wifiSeulement = true,
  }) async {
    await _chargerSiNecessaire();
    if (_chemins.containsKey(id)) return;
    if (_etats[id]?.enCours ?? false) return;

    if (!await _reseauAutorise(wifiSeulement: wifiSeulement)) {
      _publier(
        id,
        EtatTelechargement(
          statut: StatutTelechargement.erreur,
          message: wifiSeulement
              ? 'Connecte-toi au Wi-Fi pour télécharger.'
              : 'Pas de connexion internet.',
        ),
      );
      return;
    }

    final base = await _repertoire();
    final ext = _devinerExtension(url);
    final absolu = p.join(base.path, '$id$ext');
    final temp = File('$absolu.part');

    // Reprise : si un .part partiel existe, on demande l'octet suivant.
    var dejaRecus = 0;
    if (await temp.exists()) {
      try {
        dejaRecus = await temp.length();
      } on FileSystemException {
        dejaRecus = 0;
      }
    }

    _publier(
      id,
      EtatTelechargement(
        statut: StatutTelechargement.enCours,
        octetsRecus: dejaRecus,
      ),
    );

    final completeur = Completer<void>();
    _completeurs[id] = completeur;
    IOSink? flux;
    try {
      final requete = http.Request('GET', Uri.parse(url));
      if (dejaRecus > 0) {
        requete.headers['range'] = 'bytes=$dejaRecus-';
      }
      final reponse = await _client.send(requete);

      // 416 = .part plus gros que le fichier distant → on repart de zéro.
      if (reponse.statusCode == 416) {
        try {
          await temp.delete();
        } on FileSystemException {
          // best effort
        }
        // Efface l'état enCours sans notifier pour autoriser la récursion
        // (telecharger refuse si enCours est actif).
        _etats.remove(id);
        await telecharger(id, url, wifiSeulement: wifiSeulement);
        return;
      }
      if (reponse.statusCode >= 400) {
        throw http.ClientException(
          'HTTP ${reponse.statusCode}',
          Uri.tryParse(url),
        );
      }

      // 200 OK = serveur ignore Range → repartir de zéro, 206 = reprise.
      final reprise = reponse.statusCode == 206 && dejaRecus > 0;
      final tailleReponse = reponse.contentLength ?? 0;
      final total = reprise ? dejaRecus + tailleReponse : tailleReponse;
      var recus = reprise ? dejaRecus : 0;
      flux = reprise
          ? temp.openWrite(mode: FileMode.append)
          : temp.openWrite();
      _flux[id] = flux;

      final abonnement = reponse.stream.listen(
        (chunk) {
          flux!.add(chunk);
          recus += chunk.length;
          _publier(
            id,
            EtatTelechargement(
              statut: StatutTelechargement.enCours,
              octetsRecus: recus,
              octetsTotal: total,
            ),
          );
        },
        onError: (Object e) {
          if (!completeur.isCompleted) completeur.completeError(e);
        },
        onDone: () {
          if (!completeur.isCompleted) completeur.complete();
        },
        cancelOnError: true,
      );
      _abonnements[id] = abonnement;
      await completeur.future;

      await flux.flush();
      await flux.close();
      _flux.remove(id);
      flux = null;
      await _abonnements.remove(id)?.cancel();
      _completeurs.remove(id);
      await temp.rename(absolu);
      _chemins[id] = absolu;
      await _sauvegarder();
      _publier(
        id,
        EtatTelechargement(
          statut: StatutTelechargement.telecharge,
          octetsRecus: recus,
          octetsTotal: total <= 0 ? recus : total,
          cheminLocal: absolu,
        ),
      );
    } catch (_) {
      await _abonnements.remove(id)?.cancel();
      _flux.remove(id);
      _completeurs.remove(id);
      try {
        await flux?.close();
      } catch (_) {
        // best effort
      }
      // Garde le .part sur erreur : la prochaine tentative reprend d'où
      // elle s'est arrêtée (si on a reçu au moins un octet).
      final etatActuel = _etats[id];
      if (etatActuel?.statut == StatutTelechargement.annule ||
          etatActuel?.statut == StatutTelechargement.aucun) {
        // Déjà publié par annuler() — on sort sans écraser.
        return;
      }
      _publier(
        id,
        const EtatTelechargement(
          statut: StatutTelechargement.erreur,
          message: 'Téléchargement interrompu. Réessaie.',
        ),
      );
    }
  }

  /// Annule le téléchargement en cours : coupe le stream réseau, ferme le
  /// fichier partiel et supprime le `.part` pour libérer l'espace. L'état
  /// repasse à `aucun` (prêt à ré-essayer).
  Future<void> annuler(String id) async {
    final etat = _etats[id];
    if (etat == null || !etat.enCours) return;
    _publier(
      id,
      const EtatTelechargement(statut: StatutTelechargement.annule),
    );
    await _abonnements.remove(id)?.cancel();
    final flux = _flux.remove(id);
    if (flux != null) {
      try {
        await flux.close();
      } catch (_) {
        // best effort
      }
    }
    // Débloque le completer de la boucle `telecharger` pour qu'elle sorte
    // proprement sans publier d'erreur par-dessus notre `annule`.
    final completeur = _completeurs.remove(id);
    if (completeur != null && !completeur.isCompleted) {
      completeur.completeError(const _AnnulationDemandee());
    }
    final base = await _repertoire();
    for (final e in {_devinerExtension(''), '.mp3', '.m4a', '.aac'}) {
      final partiel = File('${p.join(base.path, '$id$e')}.part');
      if (await partiel.exists()) {
        try {
          await partiel.delete();
        } on FileSystemException {
          // best effort
        }
      }
    }
    _publier(id, const EtatTelechargement());
  }

  /// Nombre d'octets occupés par les podcasts téléchargés. Agrège la taille
  /// réelle des fichiers listés dans l'index — pratique pour un compteur
  /// « Stockage hors ligne » dans les Paramètres.
  Future<int> tailleOccupeeOctets() async {
    await _chargerSiNecessaire();
    var total = 0;
    for (final chemin in _chemins.values) {
      try {
        total += await File(chemin).length();
      } on FileSystemException {
        // fichier disparu depuis — ignoré (purgé au prochain restart).
      }
    }
    return total;
  }

  /// Nombre de podcasts actuellement téléchargés.
  Future<int> nombreTelecharges() async {
    await _chargerSiNecessaire();
    return _chemins.length;
  }

  /// Supprime tous les podcasts téléchargés et purge l'index. Utilisé par
  /// l'écran Paramètres pour libérer l'espace en un seul geste.
  Future<void> purgerTout() async {
    await _chargerSiNecessaire();
    final ids = _chemins.keys.toList();
    for (final id in ids) {
      await supprimer(id);
    }
  }

  /// Supprime le fichier local et oublie l'entrée. Utilisé par l'UI pour
  /// libérer de l'espace quand un podcast ne sert plus.
  Future<void> supprimer(String id) async {
    await _chargerSiNecessaire();
    final chemin = _chemins.remove(id);
    if (chemin != null) {
      final f = File(chemin);
      if (await f.exists()) {
        try {
          await f.delete();
        } on FileSystemException {
          // best effort
        }
      }
      await _sauvegarder();
    }
    _publier(id, const EtatTelechargement());
  }

  Future<bool> _reseauAutorise({required bool wifiSeulement}) async {
    final hook = _reseauTest;
    if (hook != null) return hook(wifiSeulement: wifiSeulement);
    final res = await _connectivity.checkConnectivity();
    final enLigne = res.any((r) => r != ConnectivityResult.none);
    if (!enLigne) return false;
    if (!wifiSeulement) return true;
    return res.contains(ConnectivityResult.wifi) ||
        res.contains(ConnectivityResult.ethernet);
  }

  Future<void> _chargerSiNecessaire() async {
    if (_charge) return;
    _charge = true;
    final prefs = await SharedPreferences.getInstance();
    final brut = prefs.getString(_cle);
    if (brut == null || brut.isEmpty) return;
    try {
      final json = jsonDecode(brut) as Map<String, dynamic>;
      final base = await _repertoire();
      for (final entree in json.entries) {
        final relatif = entree.value as String;
        final absolu = p.join(base.path, relatif);
        if (await File(absolu).exists()) {
          _chemins[entree.key] = absolu;
        }
      }
    } catch (_) {
      // Index corrompu — on repart propre.
    }
  }

  Future<void> _sauvegarder() async {
    final base = await _repertoire();
    final prefs = await SharedPreferences.getInstance();
    final map = {
      for (final entree in _chemins.entries)
        entree.key: p.relative(entree.value, from: base.path),
    };
    await prefs.setString(_cle, jsonEncode(map));
  }

  void _publier(String id, EtatTelechargement e) {
    _etats[id] = e;
    _controleurs[id]?.add(e);
  }

  String _devinerExtension(String url) {
    final chemin = Uri.tryParse(url)?.path ?? '';
    final ext = p.extension(chemin);
    if (ext.isNotEmpty && ext.length <= 5) return ext;
    return '.mp3';
  }
}

/// Marqueur interne jeté par [TelechargementsPodcast.annuler] pour faire
/// sortir proprement la boucle de [TelechargementsPodcast.telecharger]
/// sans publier d'état d'erreur par-dessus `annule`.
class _AnnulationDemandee implements Exception {
  const _AnnulationDemandee();
}
