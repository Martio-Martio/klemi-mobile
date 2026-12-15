import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Configuration/matieres.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/explorer_repository.dart';
import '../../Repositories/reprise_repository.dart';
import '../../Services/api_exception.dart';
import '../../Services/debouncer.dart';
import '../../Services/historique_recherche.dart';
import '../../Services/social_api.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/ligne_contenu.dart';
import '../../Widgets/matieres_widgets.dart';
import '../../Widgets/skeleton.dart';
import '../Social/profil_createur_page.dart';

enum TriContenu { populaire, recent }

extension TriContenuLibelle on TriContenu {
  String get libelle => switch (this) {
        TriContenu.populaire => 'Populaire',
        TriContenu.recent => 'Récent',
      };
}

/// Onglet Explorer : recherche, matières, enseignants, tendances.
class ExplorerPage extends StatefulWidget {
  final void Function(ContenuResume)? onOuvrir;
  final ExplorerRepository? repository;
  final RepriseRepository? reprise;
  const ExplorerPage({
    super.key,
    this.onOuvrir,
    this.repository,
    this.reprise,
  });

  @override
  State<ExplorerPage> createState() => _ExplorerPageState();
}

class _ExplorerPageState extends State<ExplorerPage> {
  final _recherche = TextEditingController();
  final _scroll = ScrollController();
  final _debouncer = Debouncer(const Duration(milliseconds: 300));
  final _historique = HistoriqueRecherche();
  late final SocialApi _social = SocialApi();
  final Set<String> _suivisEnCours = <String>{};
  late final ExplorerRepository _repository =
      widget.repository ?? ExplorerRepository();
  late final RepriseRepository? _reprise = widget.reprise;
  String _requete = '';
  String? _matiere;
  TypeContenu? _type;
  NiveauEtudes? _niveau;
  TriContenu _tri = TriContenu.populaire;
  String? _langue;
  String? _langueAudio;
  NiveauEtudes? _niveauProfil;
  List<String> _matieresProfil = const [];
  List<String> _recherchesRecentes = const [];

  bool get _enRecherche =>
      _requete.trim().isNotEmpty || _type != null || _matiere != null;

  @override
  void initState() {
    super.initState();
    _repository.addListener(_surChangement);
    _reprise?.addListener(_surChangement);
    _scroll.addListener(_surScroll);
    _chargerHistorique();
    unawaited(_reprise?.charger());
  }

  Future<void> _chargerHistorique() async {
    final liste = await _historique.lire();
    if (!mounted) return;
    setState(() => _recherchesRecentes = liste);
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
    final niveauProfil = etat.niveauEtudes;
    final matieresProfil = etat.matieres;
    final premierChargement = _langue == null;
    final changement = _langue != langue ||
        _langueAudio != langueAudio ||
        _niveauProfil != niveauProfil ||
        !_memeListe(_matieresProfil, matieresProfil);
    _langue = langue;
    _langueAudio = langueAudio;
    _niveauProfil = niveauProfil;
    _matieresProfil = List<String>.from(matieresProfil);
    if (!changement) return;
    if (premierChargement) {
      unawaited(_lancerRecherche());
    } else {
      _debouncer.run(() {
        if (mounted) _lancerRecherche();
      });
    }
  }

  bool _memeListe(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _scroll.removeListener(_surScroll);
    _scroll.dispose();
    _repository.removeListener(_surChangement);
    if (widget.repository == null) _repository.dispose();
    _reprise?.removeListener(_surChangement);
    _recherche.dispose();
    super.dispose();
  }

  void _surChangement() {
    if (mounted) setState(() {});
  }

  Future<void> _lancerRecherche() {
    _debouncer.cancel();
    final niveauEffectif = (_niveau ?? _niveauProfil)?.name;
    return _repository.rechercher(
      lang: _langue,
      langAudio: _langueAudio,
      q: _requete,
      type: _type,
      matiere: _matiere,
      niveau: niveauEffectif,
      tri: _tri == TriContenu.populaire ? null : _tri.name,
      matieresUtilisateur: _matieresProfil,
    );
  }

  Future<void> _enregistrerRecherche(String q) async {
    final valeur = q.trim();
    if (valeur.isEmpty) return;
    await _historique.ajouter(valeur);
    final liste = await _historique.lire();
    if (!mounted) return;
    setState(() => _recherchesRecentes = liste);
  }

  void _appliquerRechercheRecente(String q) {
    _modifierRecherche(() {
      _recherche.text = q;
      _requete = q;
    });
    _enregistrerRecherche(q);
  }

  Future<void> _viderHistorique() async {
    await _historique.vider();
    if (!mounted) return;
    setState(() => _recherchesRecentes = const []);
  }

  Future<void> _basculerSuivi(Createur createur) async {
    final id = createur.id;
    if (id.isEmpty || _suivisEnCours.contains(id)) return;
    final etat = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final etaitSuivi = etat.suit(id);
    etat.basculerSuivi(id);
    setState(() => _suivisEnCours.add(id));
    try {
      if (etaitSuivi) {
        await _social.unfollow(id);
      } else {
        await _social.follow(id);
      }
    } on ApiException catch (e) {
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
    } catch (_) {
      etat.basculerSuivi(id);
    } finally {
      if (mounted) setState(() => _suivisEnCours.remove(id));
    }
  }

  void _modifierRecherche(void Function() modification, {bool debounce = false}) {
    setState(modification);
    if (!debounce && _scroll.hasClients) _scroll.jumpTo(0);
    if (debounce) {
      _debouncer.run(() {
        if (mounted) _lancerRecherche();
      });
    } else {
      _lancerRecherche();
    }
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
              textInputAction: TextInputAction.search,
              onSubmitted: _enregistrerRecherche,
              onChanged: (valeur) => _modifierRecherche(() {
                _requete = valeur;
              }, debounce: true),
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
                  const SizedBox(width: 12),
                  _chipNiveau(),
                  const SizedBox(width: 6),
                  _chipTri(TriContenu.populaire),
                  const SizedBox(width: 6),
                  _chipTri(TriContenu.recent),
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
            if (!_enRecherche && _recherchesRecentes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Recherches récentes',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.texteDiscret,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _viderHistorique,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Effacer',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in _recherchesRecentes)
                    ActionChip(
                      label: Text(q),
                      avatar: const Icon(Icons.history, size: 16),
                      onPressed: () => _appliquerRechercheRecente(q),
                      backgroundColor: AppTheme.blanc,
                      labelStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamilyFallback: AppTheme.famillesSecours,
                      ),
                      side: const BorderSide(color: AppTheme.bordure),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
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
                if (_reprise != null && _reprise.items.isNotEmpty) ...[
                  Row(
                    children: [
                      const Expanded(child: _Titre('Reprendre')),
                      if (_reprise.enModeLocal)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 8),
                          child: Text(
                            'historique local',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppTheme.texteDiscret,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _reprise.items.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final c = _reprise.items[i];
                        return _CarteReprendre(
                          contenu: c,
                          onTap: () => widget.onOuvrir?.call(c),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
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
                if (matieres.isEmpty)
                  _MatieresVide(onAjouter: () => ouvrirAjoutMatiere(context))
                else GridView.count(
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
                if (matieres.isNotEmpty)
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
                    height: 168,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _repository.createurs.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (_, i) {
                        final createur = _repository.createurs[i];
                        final suivi = etat.suit(createur.id);
                        final occupe = _suivisEnCours.contains(createur.id);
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
                            width: 140,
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
                                const Spacer(),
                                SizedBox(
                                  width: double.infinity,
                                  child: BoutonSuivre(
                                    suivi: suivi,
                                    compact: true,
                                    onTap: occupe
                                        ? () {}
                                        : () => _basculerSuivi(createur),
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
                if (_langueAudioMiseEnAvant(etat.langueAudio.id)) ...[
                  _TitreLangueAudio(langueAudio: etat.langueAudio.id),
                  _railLangueAudio(contenus, etat.langueAudio.id),
                  const SizedBox(height: 14),
                ],
                const _Titre('Tendances cette semaine'),
              ] else
                _Titre(
                  contenus.isEmpty
                      ? 'Aucun résultat'
                      : '${contenus.length} résultats',
                ),
              if (_repository.enChargement && contenus.isNotEmpty)
                Opacity(
                  opacity: 0.6,
                  child: Column(
                    children: const [
                      SkeletonLigne(),
                      SkeletonLigne(),
                      SkeletonLigne(),
                    ],
                  ),
                )
              else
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

  static const Set<String> _languesMiseEnAvant = {'bm', 'sus', 'ful'};

  bool _langueAudioMiseEnAvant(String id) => _languesMiseEnAvant.contains(id);

  Widget _railLangueAudio(List<ContenuResume> contenus, String langueAudio) {
    final filtres = contenus
        .where((c) => c.langueAudio == langueAudio)
        .take(10)
        .toList();
    if (filtres.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Bientôt plus de contenus dans ta langue audio préférée.',
          style: TextStyle(fontSize: 12, color: AppTheme.texteDiscret),
        ),
      );
    }
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filtres.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final c = filtres[i];
          return InkWell(
            onTap: () => widget.onOuvrir?.call(c),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 180,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.blanc,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.bordure),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.titre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      fontFamilyFallback: AppTheme.famillesSecours,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    c.createurPseudo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.texteDiscret,
                      fontFamilyFallback: AppTheme.famillesSecours,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chipNiveau() {
    final actif = _niveau != null && _niveau != _niveauProfil;
    final libelle = (_niveau ?? _niveauProfil)?.libelle ?? 'Niveau';
    return ActionChip(
      label: Text(libelle),
      avatar: const Icon(Icons.school_outlined, size: 16),
      onPressed: _ouvrirSelecteurNiveau,
      backgroundColor: actif ? AppTheme.bleuClair : AppTheme.blanc,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppTheme.navy,
      ),
      side: BorderSide(color: actif ? AppTheme.bleu : AppTheme.bordure),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      visualDensity: VisualDensity.compact,
    );
  }

  Future<void> _ouvrirSelecteurNiveau() async {
    final choix = await showModalBottomSheet<NiveauEtudes?>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Explorer un autre niveau',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.restart_alt),
              title: Text('Mon niveau (${_niveauProfil?.libelle ?? '-'})'),
              onTap: () => Navigator.pop(ctx, null),
            ),
            const Divider(height: 1),
            for (final n in NiveauEtudes.values)
              ListTile(
                title: Text(n.libelle),
                trailing: _niveau == n
                    ? const Icon(Icons.check, color: AppTheme.bleu)
                    : null,
                onTap: () => Navigator.pop(ctx, n),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    _modifierRecherche(() => _niveau = choix);
  }

  Widget _chipTri(TriContenu tri) {
    final actif = _tri == tri;
    return ChoiceChip(
      label: Text(tri.libelle),
      selected: actif,
      onSelected: (_) => _modifierRecherche(() => _tri = tri),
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

class _CarteReprendre extends StatelessWidget {
  final ContenuResume contenu;
  final VoidCallback onTap;
  const _CarteReprendre({required this.contenu, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final icone = switch (contenu.type) {
      TypeContenu.quiz => Icons.quiz_outlined,
      TypeContenu.fiche => Icons.article_outlined,
      TypeContenu.podcast => Icons.headphones_outlined,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 180,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.blanc,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.bordure),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 22, color: AppTheme.navy),
            const SizedBox(height: 6),
            Text(
              contenu.titre,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                fontFamilyFallback: AppTheme.famillesSecours,
              ),
            ),
            const Spacer(),
            Text(
              contenu.createurPseudo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.texteDiscret,
                fontFamilyFallback: AppTheme.famillesSecours,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TitreLangueAudio extends StatelessWidget {
  final String langueAudio;
  const _TitreLangueAudio({required this.langueAudio});

  @override
  Widget build(BuildContext context) {
    final nom = switch (langueAudio) {
      'bm' => 'bamanankan',
      'sus' => 'soso',
      'ful' => 'pular',
      _ => langueAudio,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        'Nouveau en $nom',
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          fontFamilyFallback: AppTheme.famillesSecours,
        ),
      ),
    );
  }
}

class _MatieresVide extends StatelessWidget {
  final VoidCallback onAjouter;
  const _MatieresVide({required this.onAjouter});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.bleuClair,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.bleu),
      ),
      child: Column(
        children: [
          const Icon(Icons.auto_stories_outlined, color: AppTheme.navy, size: 32),
          const SizedBox(height: 8),
          const Text(
            'Ajoute tes matières pour recevoir des suggestions adaptées.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onAjouter,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Ajouter une matière'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.navy,
              side: const BorderSide(color: AppTheme.bleu, width: 2),
            ),
          ),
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
