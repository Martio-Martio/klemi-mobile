import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/feed_repository.dart';
import '../../Services/mobile_feed_api.dart';
import '../../Services/social_api.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/ligne_contenu.dart';
import '../Social/profil_createur_page.dart';

class AbonnementsPage extends StatefulWidget {
  final void Function(ContenuResume)? onOuvrir;
  final FeedRepository? repository;
  final SocialApi? api;
  const AbonnementsPage({super.key, this.onOuvrir, this.repository, this.api});

  @override
  State<AbonnementsPage> createState() => _AbonnementsPageState();
}

class _AbonnementsPageState extends State<AbonnementsPage> {
  late final FeedRepository _repository =
      widget.repository ?? FeedRepository.instance;
  late final SocialApi _api = widget.api ?? SocialApi();
  List<Createur> _createurs = const [];
  bool _chargement = true;
  String? _erreur;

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
      final etat = context.read<AppState>();
      await etat.synchroniserSuivis(_api);
      final suivis = <Createur>[];
      String? curseur;
      do {
        final page = await _api.getFollowingPage(cursor: curseur);
        suivis.addAll(page.createurs);
        curseur = page.curseurSuivant;
      } while (curseur != null);
      await _repository.rafraichir(
        TabFeed.abonnements,
        lang: etat.langue.id,
        langAudio: etat.langueAudio.id,
      );
      if (!mounted) return;
      setState(() {
        _createurs = suivis;
        _chargement = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erreur = 'Impossible de charger tes abonnements.';
        _chargement = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        final feed = _repository.etat(TabFeed.abonnements);
        final nouveautes = feed.items.map(_resume).toList();
        return RefreshIndicator(
          onRefresh: _charger,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              Text(
                '${_createurs.length} abonnements',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (_createurs.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 92,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final c in _createurs)
                        InkWell(
                          onTap: () => Navigator.of(context).push(
                            routeGlissante(
                              ProfilCreateurPage(
                                createur: c,
                                api: _api,
                                onOuvrir: widget.onOuvrir,
                              ),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 76,
                            child: Column(
                              children: [
                                Avatar(initiales: c.initiales, taille: 52),
                                const SizedBox(height: 6),
                                Text(
                                  c.pseudo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Nouveautés',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              if (_chargement || feed.enChargement && feed.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_erreur != null ||
                  feed.erreur != null && feed.items.isEmpty) ...[
                Text(
                  _erreur ?? feed.erreur!.message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.texteSecondaire),
                ),
                Center(
                  child: TextButton(
                    onPressed: _charger,
                    child: const Text('Réessayer'),
                  ),
                ),
              ] else if (nouveautes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Suis des enseignants pour voir leurs nouveaux contenus ici.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.texteDiscret),
                  ),
                )
              else
                for (final n in nouveautes) ...[
                  LigneContenu(
                    contenu: n,
                    sousTitre: n.publieLe.millisecondsSinceEpoch == 0
                        ? null
                        : ilYA(n.publieLe),
                    onTap: () => widget.onOuvrir?.call(n),
                  ),
                  const SizedBox(height: 8),
                ],
              if (feed.curseurSuivant != null)
                TextButton(
                  onPressed: feed.enChargement
                      ? null
                      : () {
                          final etat = context.read<AppState>();
                          _repository.pageSuivante(
                            TabFeed.abonnements,
                            lang: etat.langue.id,
                            langAudio: etat.langueAudio.id,
                          );
                        },
                  child: Text(feed.enChargement ? 'Chargement…' : 'Voir plus'),
                ),
            ],
          ),
        );
      },
    );
  }

  ContenuResume _resume(FeedItem item) => ContenuResume(
    id: item.id,
    type: item.type,
    titre: item.titre,
    meta: '${item.type.name} · ${item.langue.toUpperCase()}',
    createurId: item.auteur.id,
    publieLe: item.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
  );
}
