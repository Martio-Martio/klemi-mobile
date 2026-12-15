import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Configuration/matieres.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/explorer_repository.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/ligne_contenu.dart';
import '../../Widgets/matieres_widgets.dart';
import '../Social/profil_createur_page.dart';

/// Onglet Explorer : recherche, matières, enseignants, tendances.
class ExplorerPage extends StatefulWidget {
  final void Function(ContenuResume)? onOuvrir;
  final ExplorerRepository? repository;
  const ExplorerPage({super.key, this.onOuvrir, this.repository});

  @override
  State<ExplorerPage> createState() => _ExplorerPageState();
}

class _ExplorerPageState extends State<ExplorerPage> {
  final _recherche = TextEditingController();
  final _scroll = ScrollController();
  late final ExplorerRepository _repository =
      widget.repository ?? ExplorerRepository();
  String _requete = '';
  String? _matiere;
  TypeContenu? _type;
  String? _langue;
  String? _langueAudio;
  bool _rechargementPlanifie = false;

  bool get _enRecherche =>
      _requete.trim().isNotEmpty || _type != null || _matiere != null;

  @override
  void initState() {
    super.initState();
    _repository.addListener(_surChangement);
    _scroll.addListener(_surScroll);
  }

  void _surScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels < position.maxScrollExtent - 240) return;
    if (_repository.curseurSuivant == null) return;
    if (_repository.chargementPlus || _repository.enChargement) return;
    unawaited(_repository.pageSuivante());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final etat = context.watch<AppState>();
    final langue = etat.langue.id;
    final langueAudio = etat.langueAudio.id;
    if (_langue == langue && _langueAudio == langueAudio) return;
    _langue = langue;
    _langueAudio = langueAudio;
    _planifierRecherche();
  }

  @override
  void dispose() {
    _scroll.removeListener(_surScroll);
    _scroll.dispose();
    _repository.removeListener(_surChangement);
    if (widget.repository == null) _repository.dispose();
    _recherche.dispose();
    super.dispose();
  }

  void _surChangement() {
    if (mounted) setState(() {});
  }

  void _planifierRecherche() {
    if (_rechargementPlanifie) return;
    _rechargementPlanifie = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rechargementPlanifie = false;
      if (mounted) _lancerRecherche();
    });
  }

  Future<void> _lancerRecherche() => _repository.rechercher(
    lang: _langue,
    langAudio: _langueAudio,
    q: _requete,
    type: _type,
    matiere: _matiere,
  );

  void _modifierRecherche(void Function() modification) {
    setState(modification);
    _lancerRecherche();
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final matieres = etat.matieres;
    final contenus = _repository.contenus;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppTheme.bleu,
        onRefresh: _lancerRecherche,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text('Explorer', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _recherche,
              onChanged: (valeur) => _modifierRecherche(() {
                _requete = valeur;
              }),
              decoration: InputDecoration(
                hintText: 'Matière, niveau, enseignant, mot‑clé…',
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppTheme.texteDiscret,
                ),
                suffixIcon: _requete.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => _modifierRecherche(() {
                          _recherche.clear();
                          _requete = '';
                        }),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chipType('Tout', null),
                  const SizedBox(width: 6),
                  _chipType('Quiz', TypeContenu.quiz),
                  const SizedBox(width: 6),
                  _chipType('Fiches', TypeContenu.fiche),
                  const SizedBox(width: 6),
                  _chipType('Podcasts', TypeContenu.podcast),
                ],
              ),
            ),
            if (_matiere != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [_chipFiltreMatiere(_matiere!)],
              ),
            ],
            const SizedBox(height: 18),
            if (_repository.enChargement && contenus.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_repository.erreur != null && contenus.isEmpty)
              _VueErreur(
                message: _repository.erreur!.message,
                onRetry: _lancerRecherche,
              )
            else ...[
              if (!_enRecherche) ...[
                Row(
                  children: [
                    const Expanded(child: _Titre('Mes matières')),
                    Text(
                      etat.niveauEtudes.libelle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.texteDiscret,
                      ),
                    ),
                  ],
                ),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.15,
                  children: [
                    for (var i = 0; i < matieres.length; i++)
                      InkWell(
                        onTap: () => _modifierRecherche(() {
                          _matiere = matieres[i];
                          _recherche.clear();
                          _requete = '';
                        }),
                        onLongPress: () => context
                            .read<AppState>()
                            .retirerMatiere(matieres[i]),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.blanc,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.bordure),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: [
                                    AppTheme.orange,
                                    AppTheme.vert,
                                    AppTheme.bleu,
                                  ][i % 3],
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  _iconeMatiere(matieres[i]),
                                  size: 16,
                                  color: AppTheme.navy,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  matieres[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    InkWell(
                      onTap: () => ouvrirAjoutMatiere(context),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.bleuClair,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.bleu, width: 2),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add, size: 26, color: AppTheme.navy),
                            SizedBox(height: 4),
                            Text(
                              'Ajouter',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Appui long sur une matière pour la retirer · modifiable aussi dans Paramètres.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppTheme.texteDiscret,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const _Titre('Enseignants à suivre'),
                if (_repository.createurs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 18),
                    child: Text(
                      'Aucun enseignant à suggérer pour le moment.',
                      style: TextStyle(color: AppTheme.texteDiscret),
                    ),
                  )
                else
                  SizedBox(
                    height: 118,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _repository.createurs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final createur = _repository.createurs[i];
                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            routeGlissante(
                              ProfilCreateurPage(
                                createur: createur,
                                onOuvrir: widget.onOuvrir,
                              ),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            width: 132,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.blanc,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppTheme.bordure),
                            ),
                            child: Column(
                              children: [
                                Avatar(
                                  initiales: createur.initiales,
                                  taille: 40,
                                  couleur: createur.id == 'klemi'
                                      ? AppTheme.bleu
                                      : AppTheme.orange,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  createur.pseudo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    fontFamilyFallback:
                                        AppTheme.famillesSecours,
                                  ),
                                ),
                                Text(
                                  '${createur.contenus} contenus',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.texteDiscret,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 18),
                const _Titre('Tendances cette semaine'),
              ] else
                _Titre(
                  contenus.isEmpty
                      ? 'Aucun résultat'
                      : '${contenus.length} résultats',
                ),
              for (final contenu in contenus) ...[
                LigneContenu(
                  contenu: contenu,
                  sousTitre: contenu.createurPseudo,
                  onTap: () => widget.onOuvrir?.call(contenu),
                ),
                const SizedBox(height: 8),
              ],
              if (contenus.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    _enRecherche
                        ? 'Essaie un autre mot‑clé, ou crée ce contenu toi‑même avec le bouton « + ».'
                        : 'Aucune tendance disponible pour le moment.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.texteDiscret),
                  ),
                ),
              if (_repository.chargementPlus)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              if (_repository.erreur != null && contenus.isNotEmpty)
                _VueErreur(
                  message: _repository.erreur!.message,
                  onRetry: _repository.curseurSuivant == null
                      ? _lancerRecherche
                      : _repository.pageSuivante,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chipFiltreMatiere(String matiere) {
    return InputChip(
      label: Text('Matière : $matiere'),
      onDeleted: () => _modifierRecherche(() => _matiere = null),
      deleteIcon: const Icon(Icons.close, size: 16),
      backgroundColor: AppTheme.bleuClair,
      labelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppTheme.navy,
        fontFamilyFallback: AppTheme.famillesSecours,
      ),
      side: const BorderSide(color: AppTheme.bleu),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _chipType(String libelle, TypeContenu? type) {
    final actif = _type == type;
    return ChoiceChip(
      label: Text(libelle),
      selected: actif,
      onSelected: (_) => _modifierRecherche(() => _type = type),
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

  static IconData _iconeMatiere(String m) {
    final x = m.toLowerCase();
    if (x.contains('histoire')) return Icons.account_balance_outlined;
    if (x.contains('géo')) return Icons.public;
    if (x.contains('math') || x.contains('stat')) return Icons.functions;
    if (x.contains('svt') || x.contains('bio') || x.contains('agro')) {
      return Icons.eco_outlined;
    }
    if (x.contains('phys') || x.contains('chim') || x.contains('électro')) {
      return Icons.bolt_outlined;
    }
    if (x.contains('français') || x.contains('philo') || x.contains('socio')) {
      return Icons.menu_book_outlined;
    }
    if (x.contains('anglais') ||
        x.contains('arabe') ||
        x.contains('espagnol') ||
        x.contains('allemand')) {
      return Icons.translate;
    }
    if (x.contains('droit') || x.contains('admin') || x.contains('politi')) {
      return Icons.gavel_outlined;
    }
    if (x.contains('éco') ||
        x.contains('gestion') ||
        x.contains('compta') ||
        x.contains('finance') ||
        x.contains('market')) {
      return Icons.trending_up;
    }
    if (x.contains('info') ||
        x.contains('génie') ||
        x.contains('méca') ||
        x.contains('archi')) {
      return Icons.memory_outlined;
    }
    if (x.contains('méde') ||
        x.contains('pharma') ||
        x.contains('anat') ||
        x.contains('nutri')) {
      return Icons.medical_services_outlined;
    }
    return Icons.school_outlined;
  }
}

class _VueErreur extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _VueErreur({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const Icon(Icons.cloud_off, color: AppTheme.rouge),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    );
  }
}

class _Titre extends StatelessWidget {
  final String t;
  const _Titre(this.t);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    );
  }
}
