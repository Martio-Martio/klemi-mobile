import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Providers/app_state.dart';
import '../../Services/lecteur_podcast.dart';
import '../../Services/mobile_feed_api.dart';
import '../../Services/preferences_transcriptions.dart';
import '../../Services/telechargements_podcast.dart';
import '../../Widgets/carte_feed.dart';
import '../../Widgets/klemi_widgets.dart';
import '../Social/commentaires_sheet.dart';

/// 2.4 · Carte podcast à deux voix avec transcription synchronisée.
class CartePodcast extends StatefulWidget {
  final PodcastItem podcast;
  final String prochain;
  final MobileFeedApi? api;
  final LecteurPodcast? lecteur;
  final TelechargementsPodcast? telechargements;
  final VoidCallback? onSuivant;

  const CartePodcast({
    super.key,
    required this.podcast,
    required this.prochain,
    this.api,
    this.lecteur,
    this.telechargements,
    this.onSuivant,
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
  late final TelechargementsPodcast _telechargements =
      widget.telechargements ?? TelechargementsPodcast.instance;
  final _prefTranscription = PreferencesTranscriptions();
  bool _transcriptionAffichee = false;
  final List<StreamSubscription<dynamic>> _abonnements = [];
  Duration _position = Duration.zero;
  Duration? _duree;
  double _vitesse = 1;
  bool _lectureEnCours = false;
  bool _chargementAudio = false;
  bool _audioInitialise = false;
  String? _erreurAudio;
  late final List<GlobalKey> _clesLignes = List.generate(
    widget.podcast.transcript.length,
    (_) => GlobalKey(),
  );
  int _derniereLigne = -1;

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
        if (!mounted) return;
        setState(() => _position = position);
        _scrollerVersLigne(_ligneActive);
      }),
      _lecteur.durees.listen((duree) {
        if (mounted) setState(() => _duree = duree);
      }),
      _lecteur.lectures.listen((lecture) {
        if (mounted) setState(() => _lectureEnCours = lecture);
      }),
    ]);
    unawaited(_initialiserAudio());
    unawaited(_chargerPrefTranscription());
  }

  Future<void> _chargerPrefTranscription() async {
    final affichee = await _prefTranscription.estAffichee(widget.podcast.id);
    if (!mounted) return;
    setState(() => _transcriptionAffichee = affichee);
  }

  Future<void> _basculerTranscription() async {
    final nouveau = !_transcriptionAffichee;
    setState(() => _transcriptionAffichee = nouveau);
    await _prefTranscription.definir(widget.podcast.id, nouveau);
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
    final cheminLocal = await _telechargements.cheminLocal(widget.podcast.id);
    final aUneUrl = url != null && url.isNotEmpty;
    if (!aUneUrl && cheminLocal == null) {
      if (!mounted) return;
      setState(() => _erreurAudio = 'Audio indisponible pour ce podcast.');
      return;
    }
    _chargementAudio = true;
    try {
      final duree = cheminLocal != null
          ? await _lecteur.chargerFichier(cheminLocal)
          : await _lecteur.charger(url!);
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

  /// Appelée par [_BoutonTelechargement] avant de démarrer un DL : ajoute
  /// silencieusement le podcast à la bibliothèque s'il n'y est pas déjà, de
  /// sorte que l'utilisateur le retrouve à côté de l'icône hors ligne.
  Future<void> _assurerGarde() async {
    if (_garde || _sauvegardeEnCours) return;
    _sauvegardeEnCours = true;
    try {
      await _api.saveItem(widget.podcast.id);
      if (!mounted) return;
      setState(() => _garde = true);
    } catch (_) {
      // Silencieux : ne pas bloquer le téléchargement si le save échoue.
    } finally {
      _sauvegardeEnCours = false;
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

  void _scrollerVersLigne(int i) {
    if (i < 0 || i >= _clesLignes.length) return;
    if (i == _derniereLigne) return;
    _derniereLigne = i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _clesLignes[i].currentContext;
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignment: 0.3,
      );
    });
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
      onProchain: widget.onSuivant,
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
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.25,
              letterSpacing: -0.2,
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
                    _BoutonTelechargement(
                      podcastId: widget.podcast.id,
                      audioUrl: widget.podcast.audioUrl,
                      service: _telechargements,
                      surMessage: _indisponible,
                      surDebutTelechargement: _assurerGarde,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _enteteTranscription(p),
          if (_transcriptionAffichee) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < p.transcript.length; i++)
              _LigneTranscription(
                key: _clesLignes[i],
                ligne: p.transcript[i],
                active: i == _ligneActive,
                couleurVoix: p.transcript[i].voix == p.voix.first
                    ? AppTheme.bleuFonce
                    : AppTheme.vertFonce,
              ),
          ],
        ],
      ),
    );
  }

  Widget _enteteTranscription(PodcastItem p) {
    final nbLignes = p.transcript.length;
    final hint = _transcriptionAffichee
        ? 'Masquer la transcription'
        : nbLignes == 0
            ? 'Transcription'
            : 'Afficher la transcription ($nbLignes lignes)';
    return InkWell(
      onTap: nbLignes == 0 ? null : _basculerTranscription,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(
              _transcriptionAffichee
                  ? Icons.subtitles_outlined
                  : Icons.subtitles_off_outlined,
              size: 18,
              color: AppTheme.texteSecondaire,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                hint,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.texteSecondaire,
                  fontFamilyFallback: AppTheme.famillesSecours,
                ),
              ),
            ),
            if (nbLignes > 0)
              Icon(
                _transcriptionAffichee
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                size: 20,
                color: AppTheme.texteSecondaire,
              ),
          ],
        ),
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
  final String libelle;
  final VoidCallback? onTap;
  const _Petit({required this.libelle, this.onTap});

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
        child: Text(
          libelle,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _BoutonTelechargement extends StatefulWidget {
  final String podcastId;
  final String? audioUrl;
  final TelechargementsPodcast service;
  final void Function(String message) surMessage;
  final Future<void> Function()? surDebutTelechargement;

  const _BoutonTelechargement({
    required this.podcastId,
    required this.audioUrl,
    required this.service,
    required this.surMessage,
    this.surDebutTelechargement,
  });

  @override
  State<_BoutonTelechargement> createState() => _BoutonTelechargementState();
}

class _BoutonTelechargementState extends State<_BoutonTelechargement>
    with SingleTickerProviderStateMixin {
  late EtatTelechargement _etat = widget.service.etat(widget.podcastId);
  StreamSubscription<EtatTelechargement>? _abonnement;
  late final AnimationController _pulsation;

  @override
  void initState() {
    super.initState();
    _pulsation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _abonnement = widget.service.suivre(widget.podcastId).listen((e) {
      if (!mounted) return;
      final termineAvant = _etat.termine;
      setState(() => _etat = e);
      if (e.enCours && !_pulsation.isAnimating) {
        _pulsation.repeat(reverse: true);
      } else if (!e.enCours && _pulsation.isAnimating) {
        _pulsation.stop();
      }
      if (e.termine && !termineAvant) {
        widget.surMessage('Podcast disponible hors ligne.');
      } else if (e.statut == StatutTelechargement.erreur && e.message != null) {
        widget.surMessage(e.message!);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_abonnement?.cancel());
    _pulsation.dispose();
    super.dispose();
  }

  Future<void> _basculer() async {
    if (_etat.termine) {
      final confirmer = await _confirmerSuppression();
      if (confirmer == true) {
        await widget.service.supprimer(widget.podcastId);
      }
      return;
    }
    if (_etat.enCours) return;
    final url = widget.audioUrl?.trim();
    if (url == null || url.isEmpty) {
      widget.surMessage('Aucune piste à télécharger.');
      return;
    }
    final wifiSeulement = context.read<AppState>().telechargerWifiSeulement;
    // Ajoute le podcast à la bibliothèque avant le DL pour qu'il soit
    // retrouvable dans « Ma bibliothèque » dès le départ. Silencieux si
    // déjà gardé ou si le serveur refuse.
    await widget.surDebutTelechargement?.call();
    await widget.service.telecharger(
      widget.podcastId,
      url,
      wifiSeulement: wifiSeulement,
    );
  }

  Future<void> _longPress() async {
    if (!_etat.enCours) return;
    final confirmer = await _confirmerAnnulation();
    if (confirmer == true) {
      await widget.service.annuler(widget.podcastId);
    }
  }

  Future<bool?> _confirmerSuppression() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le téléchargement ?'),
        content: const Text(
          'Ce podcast ne sera plus disponible hors ligne.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmerAnnulation() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler le téléchargement ?'),
        content: const Text(
          'Le fichier partiel sera supprimé. Tu pourras relancer plus tard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Annuler le DL'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = _etat;
    final enCours = e.enCours;
    final termine = e.termine;
    final erreur = e.statut == StatutTelechargement.erreur;
    final couleurBordure = termine
        ? AppTheme.vert
        : erreur
        ? AppTheme.rougeFonce
        : AppTheme.bordure;
    final couleurIcone = termine
        ? AppTheme.vertFonce
        : erreur
        ? AppTheme.rougeFonce
        : AppTheme.navy;
    final icone = termine
        ? Icons.download_done
        : erreur
        ? Icons.refresh
        : Icons.download_outlined;
    final tooltip = termine
        ? 'Disponible hors ligne — appuie pour supprimer'
        : enCours
        ? 'Téléchargement en cours — appui long pour annuler'
        : erreur
        ? 'Téléchargement échoué — réessayer'
        : 'Télécharger pour écouter hors ligne';

    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: const Key('podcast-telecharger'),
        onTap: _basculer,
        onLongPress: enCours ? _longPress : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: couleurBordure),
            color: termine ? AppTheme.vertClair : null,
          ),
          alignment: Alignment.center,
          child: enCours
              ? _ProgressionCirculaire(
                  progression: e.indetermine ? null : e.progression,
                  animation: _pulsation,
                )
              : Icon(icone, size: 20, color: couleurIcone),
        ),
      ),
    );
  }
}

class _ProgressionCirculaire extends StatelessWidget {
  /// `null` → mode indéterminé (serveur sans Content-Length).
  final double? progression;
  final Animation<double> animation;

  const _ProgressionCirculaire({
    required this.progression,
    required this.animation,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            value: progression,
            strokeWidth: 3,
            backgroundColor: AppTheme.bordure,
            valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.bleu),
          ),
        ),
        if (progression != null)
          Text(
            '${(progression! * 100).round()}',
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: AppTheme.navy,
            ),
          )
        else
          FadeTransition(
            opacity: animation,
            child: const Icon(
              Icons.download_rounded,
              size: 12,
              color: AppTheme.bleu,
            ),
          ),
      ],
    );
  }
}

class _LigneTranscription extends StatelessWidget {
  final LigneTranscript ligne;
  final bool active;
  final Color couleurVoix;
  const _LigneTranscription({
    super.key,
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
