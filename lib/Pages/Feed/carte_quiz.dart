import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Providers/app_state.dart';
import '../../Services/mobile_feed_api.dart';
import '../../Widgets/carte_feed.dart';
import '../../Widgets/klemi_widgets.dart';
import '../Social/commentaires_sheet.dart';
import 'resultat_page.dart';

/// 2.1 · Carte quiz jouable dans le feed.
class CarteQuiz extends StatefulWidget {
  final QuizItem quiz;
  final String prochain;
  final VoidCallback onSuivant;
  final MobileFeedApi? api; // injectable pour les tests

  const CarteQuiz({
    super.key,
    required this.quiz,
    required this.prochain,
    required this.onSuivant,
    this.api,
  });

  @override
  State<CarteQuiz> createState() => _CarteQuizState();
}

class _CarteQuizState extends State<CarteQuiz> {
  late QuizItem _quiz = widget.quiz;
  int? _choix;
  String? _explicationServeur;
  int? _pointsGagnesServeur;
  bool _envoiEnCours = false;
  bool _chargementSuivant = false;
  bool _erreurChargement = false;
  bool _aime = false;
  bool _garde = false;
  bool _sauvegardeEnCours = false;
  int _bonnesReponses = 0;
  int _questionsRepondues = 0;
  int _pointsSerie = 0;
  late int _likes = widget.quiz.likes;

  late final MobileFeedApi _api = widget.api ?? MobileFeedApi();

  bool get _repondu => _choix != null;
  bool get _bonne => _choix == _quiz.bonneReponse;
  int get _points => _pointsGagnesServeur ?? (_bonne ? 20 : 0);
  String get _explication => _explicationServeur ?? _quiz.explication;

  Future<void> _repondre(int i) async {
    if (_repondu || _envoiEnCours) return;

    // Optimiste : on affiche immédiatement la correction locale, puis on
    // réconcilie avec la réponse serveur (points + explication).
    setState(() {
      _choix = i;
      _envoiEnCours = true;
    });

    final etat = context.read<AppState>();
    try {
      final reponse = await _api.answerQuiz(_quiz.id, i);
      if (!mounted) return;
      setState(() {
        _explicationServeur = reponse.explication;
        _pointsGagnesServeur = reponse.pointsGagnes;
        _questionsRepondues++;
        if (reponse.correct) _bonnesReponses++;
        _pointsSerie += reponse.pointsGagnes;
        _envoiEnCours = false;
      });
      if (reponse.pointsGagnes > 0) etat.ajouterPoints(reponse.pointsGagnes);
    } catch (_) {
      // Mode offline, backend indisponible, ou ApiClient pas encore branché
      // (contexte test) : on tombe en fallback local — jamais bloquer l'UX.
      if (!mounted) return;
      setState(() {
        _envoiEnCours = false;
        _questionsRepondues++;
        if (_bonne) _bonnesReponses++;
        if (_bonne) _pointsSerie += 20;
      });
      if (_bonne) etat.ajouterPoints(20);
    }
  }

  Future<void> _questionSuivante() async {
    if (_chargementSuivant) return;
    setState(() {
      _chargementSuivant = true;
      _erreurChargement = false;
    });
    try {
      final item = await _api.fetchOne(_quiz.id);
      if (!mounted) return;
      setState(() {
        _quiz = item as QuizItem;
        _choix = null;
        _explicationServeur = null;
        _pointsGagnesServeur = null;
        _chargementSuivant = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chargementSuivant = false;
        _erreurChargement = true;
      });
    }
  }

  /// Toggle like optimiste : flip local immédiat, rollback si l'API échoue.
  Future<void> _toggleLike() async {
    final etaitAime = _aime;
    setState(() {
      _aime = !_aime;
      _likes += _aime ? 1 : -1;
    });
    try {
      if (etaitAime) {
        await _api.unlikeItem(_quiz.id);
      } else {
        await _api.likeItem(_quiz.id);
      }
    } catch (_) {
      // Rollback silencieux — resync au prochain fetch du feed.
      if (!mounted) return;
      setState(() {
        _aime = etaitAime;
        _likes = _quiz.likes + (etaitAime ? 1 : 0);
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
      await _api.saveItem(_quiz.id);
      if (!mounted) return;
      setState(() => _garde = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Quiz ajouté à ta bibliothèque.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de garder ce quiz pour le moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _sauvegardeEnCours = false);
    }
  }

  void _bientot(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Bientôt disponible.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _quiz;
    return CarteFeed(
      item: q,
      prochain: widget.prochain,
      couleurAccent: AppTheme.orange,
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
            titre: q.titre,
            contentId: q.id,
            type: TypeContenu.quiz,
          ),
        ),
        ActionRail(
          _garde ? Icons.bookmark : Icons.bookmark_border,
          _garde ? 'Gardé' : 'Garder',
          onTap: _garder,
        ),
        ActionRail(Icons.ios_share, 'Partager', onTap: () => _bientot(context)),
      ],
      contenu: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ChipType(libelle: 'Quiz', icone: Icons.help_outline, couleur: AppTheme.orange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Question ${q.numero} / ${q.total} · ${q.matiere}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.texteSecondaire),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            q.titre,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.3,
              color: AppTheme.navy,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < q.reponses.length; i++) ...[
            _Reponse(
              lettre: String.fromCharCode(65 + i),
              texte: q.reponses[i],
              etat: !_repondu
                  ? _EtatReponse.neutre
                  : i == q.bonneReponse
                      ? _EtatReponse.bonne
                      : i == _choix
                          ? _EtatReponse.mauvaise
                          : _EtatReponse.estompee,
              onTap: () => _repondre(i),
            ),
            const SizedBox(height: 10),
          ],
          if (_repondu) ...[
            const SizedBox(height: 4),
            CarteBlanche(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _bonne
                        ? 'Bonne réponse ! +$_points pts'
                        : 'Pas tout à fait — la bonne réponse est ${String.fromCharCode(65 + q.bonneReponse)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _bonne ? AppTheme.vertFonce : AppTheme.rougeFonce,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_explication,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppTheme.texteCorps,
                        fontFamilyFallback: AppTheme.famillesSecours,
                      )),
                  if (_erreurChargement) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Impossible de charger la question suivante. Réessaie.',
                      style: TextStyle(fontSize: 13, color: AppTheme.rougeFonce),
                    ),
                  ],
                  const SizedBox(height: 12),
                  KlemiBouton(
                    libelle: _chargementSuivant
                        ? 'Chargement…'
                        : q.numero >= q.total
                            ? 'Voir le résultat'
                            : 'Question suivante',
                    icone: Icons.arrow_forward,
                    couleur: AppTheme.orange,
                    hauteur: 46,
                    onPressed: () {
                      if (q.numero >= q.total) {
                        Navigator.of(context).push(
                          routeGlissante(ResultatPage(
                            bonnesReponses: _bonnesReponses,
                            questions: _questionsRepondues,
                            pointsGagnes: _pointsSerie,
                          )),
                        );
                      } else {
                        _questionSuivante();
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _EtatReponse { neutre, bonne, mauvaise, estompee }

class _Reponse extends StatelessWidget {
  final String lettre;
  final String texte;
  final _EtatReponse etat;
  final VoidCallback onTap;

  const _Reponse({
    required this.lettre,
    required this.texte,
    required this.etat,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color bordure = AppTheme.bordure;
    Color fond = AppTheme.blanc;
    Color texteCouleur = AppTheme.navy;
    Color badgeFond = AppTheme.sable;
    switch (etat) {
      case _EtatReponse.bonne:
        bordure = AppTheme.vert;
        fond = AppTheme.vertClair;
        badgeFond = AppTheme.vert;
        break;
      case _EtatReponse.mauvaise:
        bordure = AppTheme.rouge;
        fond = AppTheme.rougeClair;
        badgeFond = AppTheme.rouge;
        break;
      case _EtatReponse.estompee:
        texteCouleur = AppTheme.texteDiscret;
        break;
      case _EtatReponse.neutre:
        break;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: fond,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: bordure, width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: badgeFond,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(lettre,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                texte,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: texteCouleur,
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
