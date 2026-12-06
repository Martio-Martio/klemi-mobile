import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Services/lecteur_podcast.dart';
import '../../Services/mobile_feed_api.dart';
import '../../Widgets/carte_feed.dart';
import '../../Widgets/klemi_widgets.dart';
import '../Social/commentaires_sheet.dart';

/// 2.4 · Carte podcast à deux voix avec transcription synchronisée.
class CartePodcast extends StatefulWidget {
  final PodcastItem podcast;
  final String prochain;
  final MobileFeedApi? api;
  final LecteurPodcast? lecteur;

  const CartePodcast({
    super.key,
    required this.podcast,
    required this.prochain,
    this.api,
    this.lecteur,
  });

  @override
  State<CartePodcast> createState() => _CartePodcastState();
}

class _CartePodcastState extends State<CartePodcast> {
  late bool _aime = widget.podcast.likedByMe;
  late bool _garde = widget.podcast.savedByMe;
  bool _sauvegardeEnCours = false;
  late int _likes = widget.podcast.likes;
  late final MobileFeedApi _api = widget.api ?? MobileFeedApi();
  late final LecteurPodcast _lecteur =
      widget.lecteur ?? JustAudioLecteurPodcast();
  final List<StreamSubscription<dynamic>> _abonnements = [];
  Duration _position = Duration.zero;
  Duration? _duree;
  double _vitesse = 1;
  bool _lectureEnCours = false;
  bool _chargementAudio = false;
  bool _audioInitialise = false;
  String? _erreurAudio;

  int get _positionMs => _position.inMilliseconds;
  int get _dureeMs =>
      (_duree ?? Duration(seconds: widget.podcast.dureeSec)).inMilliseconds;
  bool get _audioDisponible =>
      _audioInitialise && !_chargementAudio && _erreurAudio == null;

  @override
  void initState() {
    super.initState();
    _abonnements.addAll([
      _lecteur.positions.listen((position) {
        if (mounted) setState(() => _position = position);
      }),
      _lecteur.durees.listen((duree) {
        if (mounted) setState(() => _duree = duree);
      }),
      _lecteur.lectures.listen((lecture) {
        if (mounted) setState(() => _lectureEnCours = lecture);
      }),
    ]);
    unawaited(_initialiserAudio());
  }

  @override
  void dispose() {
    for (final abonnement in _abonnements) {
      unawaited(abonnement.cancel());
    }
    unawaited(_lecteur.dispose());
    super.dispose();
  }

  Future<void> _initialiserAudio() async {
    final url = widget.podcast.audioUrl?.trim();
    if (url == null || url.isEmpty) {
      _erreurAudio = 'Audio indisponible pour ce podcast.';
      return;
    }
    _chargementAudio = true;
    try {
      final duree = await _lecteur.charger(url);
      if (!mounted) return;
      setState(() {
        _duree = duree ?? _duree;
        _audioInitialise = true;
        _chargementAudio = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chargementAudio = false;
        _erreurAudio = 'Impossible de charger ce podcast.';
      });
    }
  }

  Future<void> _toggleLike() async {
    final etaitAime = _aime;
    setState(() {
      _aime = !_aime;
      _likes += _aime ? 1 : -1;
    });
    try {
      if (etaitAime) {
        await _api.unlikeItem(widget.podcast.id);
      } else {
        await _api.likeItem(widget.podcast.id);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _aime = etaitAime;
        _likes = widget.podcast.likes + (etaitAime ? 1 : 0);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de modifier le like pour le moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _garder() async {
    if (_garde || _sauvegardeEnCours) return;
    setState(() => _sauvegardeEnCours = true);
    try {
      await _api.saveItem(widget.podcast.id);
      if (!mounted) return;
      setState(() => _garde = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Podcast ajouté à ta bibliothèque.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de garder ce podcast pour le moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _sauvegardeEnCours = false);
    }
  }

  static const _barres = [
    18,
    30,
    44,
    26,
    52,
    38,
    20,
    46,
    56,
    34,
    24,
    48,
    30,
    40,
    54,
    22,
    36,
    50,
    28,
    44,
    18,
    32,
    46,
    26,
    40,
    20,
    34,
    48,
    30,
    22,
  ];

  void _indisponible(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _basculer() async {
    if (!_audioDisponible) return;
    try {
      if (_lectureEnCours) {
        await _lecteur.pauser();
      } else {
        await _lecteur.lire();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _erreurAudio = 'Impossible de lire ce podcast.');
    }
  }

  Future<void> _decaler(int ms) async {
    if (!_audioDisponible) return;
    final position = (_positionMs + ms).clamp(0, _dureeMs).toInt();
    try {
      await _lecteur.allerA(Duration(milliseconds: position));
    } catch (_) {
      if (!mounted) return;
      _indisponible('Impossible de changer la position de lecture.');
    }
  }

  Future<void> _changerVitesse() async {
    if (!_audioDisponible) return;
    final suivante = switch (_vitesse) {
      1.0 => 1.25,
      1.25 => 1.5,
      1.5 => 2.0,
      2.0 => 0.75,
      _ => 1.0,
    };
    try {
      await _lecteur.definirVitesse(suivante);
      if (mounted) setState(() => _vitesse = suivante);
    } catch (_) {
      if (mounted) {
        _indisponible('Impossible de changer la vitesse de lecture.');
      }
    }
  }

  String _mmss(int ms) {
    final s = ms ~/ 1000;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  int get _ligneActive {
    final t = widget.podcast.transcript;
    if (t.isEmpty) return -1;
    var active = 0;
    for (var i = 0; i < t.length; i++) {
      if (t[i].debutMs > _positionMs) break;
      active = i;
    }
    return active;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.podcast;
    final total = _dureeMs;
    final lues = total <= 0
        ? 0
        : (_barres.length * _positionMs / total).round();

    return CarteFeed(
      item: p,
      prochain: widget.prochain,
      couleurAccent: AppTheme.bleu,
      actions: [
        ActionRail(
          _aime ? Icons.favorite : Icons.favorite_border,
          formatCompteur(_likes),
          onTap: _toggleLike,
        ),
        ActionRail(
          Icons.chat_bubble_outline,
          'Avis',
          onTap: () => ouvrirCommentaires(
            context,
            titre: p.titre,
            contentId: p.id,
            type: TypeContenu.podcast,
          ),
        ),
        ActionRail(
          _garde ? Icons.bookmark : Icons.bookmark_border,
          _garde ? 'Gardé' : 'Garder',
          onTap: _garder,
        ),
        ActionRail(
          Icons.ios_share,
          'Partager',
          onTap: () => _indisponible('Le partage natif arrive bientôt.'),
        ),
      ],
      contenu: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const ChipType(
                libelle: 'Podcast',
                icone: Icons.mic_none,
                couleur: AppTheme.bleu,
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.bleuFonce),
                ),
                child: Text(
                  '${p.nomLangue} · ${p.langue.toUpperCase()}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.bleuFonce,
                    fontFamilyFallback: AppTheme.famillesSecours,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            p.titre,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.3,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < p.voix.length; i++) ...[
                _Voix(
                  nom: p.voix[i],
                  couleur: i == 0 ? AppTheme.bleu : AppTheme.vert,
                ),
                const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.blanc,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.bordure),
            ),
            child: Column(
              children: [
                if (_erreurAudio != null) ...[
                  Text(
                    _erreurAudio!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.rougeFonce,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  height: 56,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _barres.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 1.5,
                            ),
                            child: Container(
                              height: _barres[i].toDouble(),
                              decoration: BoxDecoration(
                                color: i < lues
                                    ? AppTheme.bleu
                                    : AppTheme.bordure,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_mmss(_positionMs), style: _styleTemps),
                    Text(_mmss(total), style: _styleTemps),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _Petit(
                      libelle:
                          '${_vitesse == _vitesse.roundToDouble() ? _vitesse.toStringAsFixed(0) : _vitesse}×',
                      onTap: _audioDisponible ? _changerVitesse : null,
                    ),
                    IconButton(
                      tooltip: 'Reculer de 15 s',
                      onPressed: _audioDisponible
                          ? () => _decaler(-15000)
                          : null,
                      icon: const Icon(
                        Icons.replay_10,
                        size: 28,
                        color: AppTheme.navy,
                      ),
                    ),
                    InkWell(
                      key: const Key('podcast-lecture'),
                      onTap: _audioDisponible ? _basculer : null,
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: _audioDisponible
                              ? AppTheme.bleu
                              : AppTheme.bordure,
                          shape: BoxShape.circle,
                        ),
                        child: _chargementAudio
                            ? const Padding(
                                padding: EdgeInsets.all(18),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _lectureEnCours
                                    ? Icons.pause
                                    : Icons.play_arrow,
                                size: 32,
                                color: AppTheme.navy,
                              ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Avancer de 15 s',
                      onPressed: _audioDisponible
                          ? () => _decaler(15000)
                          : null,
                      icon: const Icon(
                        Icons.forward_10,
                        size: 28,
                        color: AppTheme.navy,
                      ),
                    ),
                    _Petit(
                      icone: Icons.download_outlined,
                      onTap: () =>
                          _indisponible('Le téléchargement arrive bientôt.'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < p.transcript.length; i++)
            _LigneTranscription(
              ligne: p.transcript[i],
              active: i == _ligneActive,
              couleurVoix: p.transcript[i].voix == p.voix.first
                  ? AppTheme.bleuFonce
                  : AppTheme.vertFonce,
            ),
        ],
      ),
    );
  }

  static const _styleTemps = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppTheme.texteSecondaire,
  );
}

class _Voix extends StatelessWidget {
  final String nom;
  final Color couleur;
  const _Voix({required this.nom, required this.couleur});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      decoration: BoxDecoration(
        color: AppTheme.blanc,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.bordure),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(initiales: nom[0], couleur: couleur, taille: 28),
          const SizedBox(width: 8),
          Text(
            nom,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _Petit extends StatelessWidget {
  final String? libelle;
  final IconData? icone;
  final VoidCallback? onTap;
  const _Petit({this.libelle, this.icone, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.bordure),
        ),
        alignment: Alignment.center,
        child: icone != null
            ? Icon(icone, size: 20, color: AppTheme.navy)
            : Text(
                libelle ?? '',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

class _LigneTranscription extends StatelessWidget {
  final LigneTranscript ligne;
  final bool active;
  final Color couleurVoix;
  const _LigneTranscription({
    required this.ligne,
    required this.active,
    required this.couleurVoix,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: active ? 1 : 0.55,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppTheme.blanc : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 48,
              child: Text(
                ligne.voix,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: couleurVoix,
                  fontFamilyFallback: AppTheme.famillesSecours,
                ),
              ),
            ),
            Expanded(
              child: Text(
                ligne.texte,
                style: TextStyle(
                  fontSize: active ? 15 : 14,
                  height: 1.45,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                  fontFamilyFallback: AppTheme.famillesSecours,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
