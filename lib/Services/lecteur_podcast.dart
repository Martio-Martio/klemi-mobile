import 'package:just_audio/just_audio.dart';

abstract class LecteurPodcast {
  Stream<Duration> get positions;
  Stream<Duration?> get durees;
  Stream<bool> get lectures;

  Future<Duration?> charger(String url);

  /// Charge l'audio depuis un fichier local déjà téléchargé. Permet la
  /// lecture hors ligne sans retoucher le reste du pipeline.
  Future<Duration?> chargerFichier(String chemin);

  Future<void> lire();
  Future<void> pauser();
  Future<void> allerA(Duration position);
  Future<void> definirVitesse(double vitesse);
  Future<void> dispose();
}

class JustAudioLecteurPodcast implements LecteurPodcast {
  final AudioPlayer _player;

  JustAudioLecteurPodcast([AudioPlayer? player])
    : _player = player ?? AudioPlayer();

  @override
  Stream<Duration> get positions => _player.positionStream;

  @override
  Stream<Duration?> get durees => _player.durationStream;

  @override
  Stream<bool> get lectures => _player.playingStream;

  @override
  Future<Duration?> charger(String url) => _player.setUrl(url);

  @override
  Future<Duration?> chargerFichier(String chemin) =>
      _player.setFilePath(chemin);

  @override
  Future<void> lire() => _player.play();

  @override
  Future<void> pauser() => _player.pause();

  @override
  Future<void> allerA(Duration position) => _player.seek(position);

  @override
  Future<void> definirVitesse(double vitesse) => _player.setSpeed(vitesse);

  @override
  Future<void> dispose() => _player.dispose();
}
