import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/feed_repository.dart';
import '../../Services/api_exception.dart';
import '../../Services/social_api.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/ligne_contenu.dart';
import '../Feed/carte_fiche.dart';
import '../Feed/carte_podcast.dart';
import '../Feed/carte_quiz.dart';

/// Profil public d'un enseignant / créateur, avec bouton Suivre.
class ProfilCreateurPage extends StatefulWidget {
  final Createur createur;
  final SocialApi? api; // injectable pour les tests
  final void Function(ContenuResume)? onOuvrir;
  const ProfilCreateurPage({
    super.key,
    required this.createur,
    this.api,
    this.onOuvrir,
  });

  @override
  State<ProfilCreateurPage> createState() => _ProfilCreateurPageState();
}

class _ProfilCreateurPageState extends State<ProfilCreateurPage> {
  TypeContenu? _filtre;
  bool _switchEnCours = false;
  late Createur _createur = widget.createur;
  List<ContenuResume> _contenus = const [];
  String? _curseur;
  bool _chargement = true;
  bool _chargementPlus = false;
  String? _erreur;
  late final SocialApi _api = widget.api ?? SocialApi();

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final resultats = await Future.wait([
        _api.getCreator(widget.createur.id),
        _api.getCreatorContenus(widget.createur.id, type: _filtre?.name),
      ]);
      if (!mounted) return;
      final profil = resultats[0] as CreateurAvecContenus;
      final page = resultats[1] as PageContenusCreateur;
      setState(() {
        _createur = profil.createur;
        _contenus = page.items;
        _curseur = page.curseurSuivant;
        _chargement = false;
      });
      if (mounted) {
        context.read<AppState>().definirSuivi(profil.createur.id, profil.suivi);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.message;
        _chargement = false;
      });
    }
  }

  Future<void> _chargerPlus() async {
    final curseur = _curseur;
    if (curseur == null || _chargementPlus) return;
    setState(() => _chargementPlus = true);
    try {
      final page = await _api.getCreatorContenus(
        widget.createur.id,
        type: _filtre?.name,
        cursor: curseur,
      );
      if (!mounted) return;
      setState(() {
        _contenus = [..._contenus, ...page.items];
        _curseur = page.curseurSuivant;
        _chargementPlus = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _chargementPlus = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _basculerSuivi(
    BuildContext context,
    AppState etat,
    String id,
  ) async {
    if (_switchEnCours) return;
    final messenger = ScaffoldMessenger.of(context);
    if (id.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Créateur invalide — impossible de suivre.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final etaitSuivi = etat.suit(id);
    debugPrint('[suivre] ${etaitSuivi ? "unfollow" : "follow"} id=$id');

    etat.basculerSuivi(id);
    setState(() => _switchEnCours = true);
    try {
      if (etaitSuivi) {
        await _api.unfollow(id);
      } else {
        await _api.follow(id);
      }
    } on ApiException catch (e) {
      debugPrint(
        '[suivre] ApiException status=${e.statusCode} code=${e.code} message=${e.message}',
      );
      etat.basculerSuivi(id); // rollback
      if (!mounted) return;
      final texte = switch (e.code) {
        'CANNOT_FOLLOW_SELF' => 'Tu ne peux pas te suivre toi-même.',
        'CREATOR_NOT_FOUND' => 'Ce créateur n’existe plus.',
        _ when e.statusCode == 0 =>
          'Pas de connexion — réessaie quand le réseau sera revenu.',
        _ when e.statusCode == 401 || e.statusCode == 403 =>
          'Reconnecte-toi pour continuer.',
        _ => 'Impossible de modifier cet abonnement. Réessaie.',
      };
      messenger.showSnackBar(
        SnackBar(content: Text(texte), behavior: SnackBarBehavior.floating),
      );
    } catch (e, st) {
      debugPrint('[suivre] Erreur inattendue: $e\n$st');
      etat.basculerSuivi(id);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Impossible de modifier cet abonnement. Réessaie.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _switchEnCours = false);
    }
  }

  Future<void> _ouvrirContenu(ContenuResume contenu) async {
    final onOuvrir = widget.onOuvrir;
    if (onOuvrir != null) {
      Navigator.of(context).pop();
      onOuvrir(contenu);
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final item = await FeedRepository.instance.assurerContenu(contenu.id);
    if (!mounted) return;
    if (item == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Ce contenu n’est pas disponible. Réessaie plus tard.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await navigator.push(routeGlissante(_ContenuCreateurPage(item: item)));
  }

  @override
  Widget build(BuildContext context) {
    final c = _createur;
    final etat = context.watch<AppState>();
    final suivi = etat.suit(c.id);
    final estMoi = etat.monId.isNotEmpty && c.id == etat.monId;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const BoutonRetour(),
                IconButton(
                  tooltip: 'Partager le profil',
                  onPressed: () {},
                  icon: const Icon(Icons.ios_share, color: AppTheme.navy),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Avatar(
                  initiales: c.initiales,
                  taille: 72,
                  couleur: c.id == 'klemi' ? AppTheme.bleu : AppTheme.orange,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.nom,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${c.pseudo} · ${c.etablissement}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.texteSecondaire,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Chiffre('${c.contenus}', 'contenus'),
                const SizedBox(width: 24),
                _Chiffre(_milliers(c.abonnes), 'abonnés'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              c.bio,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: AppTheme.texteCorps,
              ),
            ),
            const SizedBox(height: 14),
            if (estMoi) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.blanc,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.bordure),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.person_outline, size: 18, color: AppTheme.navy),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "C'est ton profil public.",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.texteSecondaire,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: BoutonSuivre(
                    suivi: suivi,
                    onTap: () {
                      if (_switchEnCours) return;
                      _basculerSuivi(context, context.read<AppState>(), c.id);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: KlemiBoutonSecondaire(
                    libelle: 'Message',
                    icone: Icons.chat_bubble_outline,
                    hauteur: 44,
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('La messagerie arrive bientôt.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ),
              ],
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _filtreChip('Tout', null),
                _filtreChip('Quiz', TypeContenu.quiz),
                _filtreChip('Fiches', TypeContenu.fiche),
                _filtreChip('Podcasts', TypeContenu.podcast),
              ],
            ),
            const SizedBox(height: 10),
            if (_chargement)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_erreur != null)
              Column(
                children: [
                  Text(_erreur!, textAlign: TextAlign.center),
                  TextButton(
                    onPressed: _charger,
                    child: const Text('Réessayer'),
                  ),
                ],
              )
            else if (_contenus.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Aucun contenu dans cette catégorie pour le moment.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.texteDiscret),
                ),
              )
            else ...[
              for (final t in _contenus) ...[
                LigneContenu(
                  contenu: t,
                  sousTitre: ilYA(t.publieLe),
                  onTap: () => _ouvrirContenu(t),
                ),
                const SizedBox(height: 8),
              ],
              if (_curseur != null)
                TextButton(
                  onPressed: _chargementPlus ? null : _chargerPlus,
                  child: Text(_chargementPlus ? 'Chargement…' : 'Voir plus'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filtreChip(String libelle, TypeContenu? type) {
    final actif = _filtre == type;
    return ChoiceChip(
      label: Text(libelle),
      selected: actif,
      onSelected: (_) {
        setState(() => _filtre = type);
        _charger();
      },
      selectedColor: AppTheme.navy,
      backgroundColor: AppTheme.blanc,
      showCheckmark: false,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: actif ? AppTheme.blanc : AppTheme.navy,
      ),
      side: BorderSide(color: actif ? AppTheme.navy : AppTheme.bordure),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      visualDensity: VisualDensity.compact,
    );
  }

  static String _milliers(int n) {
    if (n >= 1000) {
      return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} k';
    }
    return '$n';
  }
}

class _ContenuCreateurPage extends StatelessWidget {
  final FeedItem item;
  const _ContenuCreateurPage({required this.item});

  @override
  Widget build(BuildContext context) {
    void retour() => Navigator.of(context).pop();
    final contenu = switch (item) {
      QuizItem quiz => CarteQuiz(
        quiz: quiz,
        prochain: 'Retour au profil',
        onSuivant: retour,
      ),
      FicheItem fiche => CarteFiche(
        fiche: fiche,
        prochain: 'Retour au profil',
        onSuivant: retour,
      ),
      PodcastItem podcast => CartePodcast(
        podcast: podcast,
        prochain: 'Retour au profil',
        onSuivant: retour,
      ),
      _ => throw StateError('Type de contenu inconnu'),
    };
    return Scaffold(body: SafeArea(child: contenu));
  }
}

class _Chiffre extends StatelessWidget {
  final String valeur;
  final String libelle;
  const _Chiffre(this.valeur, this.libelle);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          valeur,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        Text(
          libelle,
          style: const TextStyle(fontSize: 12, color: AppTheme.texteSecondaire),
        ),
      ],
    );
  }
}
