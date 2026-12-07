import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Configuration/langues.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/bibliotheque_repository.dart';
import '../../Repositories/feed_repository.dart';
import '../../Repositories/profile_repository.dart';
import '../../Services/stockage_local.dart';
import '../../Services/telechargements_podcast.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/langue_widgets.dart';
import '../../Widgets/matieres_widgets.dart';
import '../Auth/connexion_page.dart';
import 'forfaits_page.dart';

/// Paramètres : compte, langues, notifications, stockage local et déconnexion.
class ParametresPage extends StatefulWidget {
  final ProfileRepository? repository;
  final StockageLocal? stockage;
  final TelechargementsPodcast? telechargements;
  const ParametresPage({
    super.key,
    this.repository,
    this.stockage,
    this.telechargements,
  });

  @override
  State<ParametresPage> createState() => _ParametresPageState();
}

class _ParametresPageState extends State<ParametresPage> {
  late final ProfileRepository _profil =
      widget.repository ?? ProfileRepository.instance;
  late final StockageLocal _stockage = widget.stockage ?? StockageLocal();
  late final TelechargementsPodcast _telechargements =
      widget.telechargements ?? TelechargementsPodcast.instance;
  String? _erreurStockage;
  int _octetsPodcasts = 0;
  int _nbPodcasts = 0;

  @override
  void initState() {
    super.initState();
    final etat = context.read<AppState>();
    _profil.addListener(_surProfilChange);
    unawaited(_profil.charger(etat));
    unawaited(_mesurerStockage());
    unawaited(_mesurerPodcasts());
  }

  void _surProfilChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _profil.removeListener(_surProfilChange);
    super.dispose();
  }

  Future<void> _mesurerStockage() async {
    try {
      await context.read<AppState>().mesurerStockage(_stockage);
      if (mounted) setState(() => _erreurStockage = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _erreurStockage = 'Impossible de mesurer le stockage local.',
        );
      }
    }
  }

  Future<void> _mesurerPodcasts() async {
    try {
      final octets = await _telechargements.tailleOccupeeOctets();
      final nb = await _telechargements.nombreTelecharges();
      if (!mounted) return;
      setState(() {
        _octetsPodcasts = octets;
        _nbPodcasts = nb;
      });
    } catch (_) {
      // Silencieux : la section podcasts se contente d'afficher 0.
    }
  }

  Future<void> _supprimerPodcasts() async {
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer les podcasts téléchargés ?'),
        content: Text(
          'Les $_nbPodcasts podcast${_nbPodcasts > 1 ? 's' : ''} téléchargé${_nbPodcasts > 1 ? 's' : ''} ne ser${_nbPodcasts > 1 ? 'ont' : 'a'} plus disponible${_nbPodcasts > 1 ? 's' : ''} hors ligne.',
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
    if (confirmer != true) return;
    await _telechargements.purgerTout();
    await _mesurerPodcasts();
  }

  String _formatOctets(int octets) {
    if (octets < 1024) return '$octets o';
    if (octets < 1024 * 1024) return '${(octets / 1024).toStringAsFixed(0)} Ko';
    final mo = octets / (1024 * 1024);
    return '${mo.toStringAsFixed(mo >= 10 ? 0 : 1)} Mo';
  }

  Future<void> _editerChamp({
    required String titre,
    required String cle,
    required String valeur,
  }) async {
    final etat = context.read<AppState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogueEditionChamp(
        titre: titre,
        cle: cle,
        valeur: valeur,
        repository: _profil,
      ),
    );
    if (ok == true) {
      await _profil.charger(etat);
    }
  }

  Future<void> _deconnecter() async {
    final etat = context.read<AppState>();
    final navigator = Navigator.of(context);
    await BibliothequeRepository.instance.vider();
    await FeedRepository.instance.viderSession();
    _profil.viderDonnees();
    await etat.deconnecter();
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ConnexionPage()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const BoutonRetour(),
                  Text(
                    'Paramètres',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(width: 44),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  if (_profil.derniereErreur != null && !etat.profilCharge)
                    _ErreurProfil(
                      message: _profil.derniereErreur!.message,
                      onPressed: () => _profil.charger(etat),
                    ),
                  if (!etat.profilCharge && _profil.derniereErreur == null)
                    const LinearProgressIndicator(),
                  _Section(
                    titre: 'Compte',
                    enfants: [
                      _LigneValeur(
                        'Nom',
                        etat.nom,
                        onTap: etat.profilCharge
                            ? () => _editerChamp(
                                titre: 'Nom',
                                cle: 'nom',
                                valeur: etat.nom,
                              )
                            : null,
                      ),
                      _LigneValeur('Numéro WhatsApp', etat.telephone),
                      _LigneValeur(
                        'Classe',
                        etat.classe,
                        onTap: etat.profilCharge
                            ? () => _editerChamp(
                                titre: 'Classe',
                                cle: 'classe',
                                valeur: etat.classe,
                              )
                            : null,
                      ),
                      _LigneValeur(
                        'Établissement',
                        etat.etablissement,
                        onTap: etat.profilCharge
                            ? () => _editerChamp(
                                titre: 'Établissement',
                                cle: 'etablissement',
                                valeur: etat.etablissement,
                              )
                            : null,
                      ),
                      _LigneValeur(
                        'Forfait',
                        etat.forfait.isEmpty ? '' : 'Klemi ${etat.forfait}',
                        onTap: () => Navigator.of(
                          context,
                        ).push(routeGlissante(const ForfaitsPage())),
                      ),
                    ],
                  ),
                  _Section(
                    titre: 'Niveau et matières',
                    sousTitre:
                        'Collège, lycée, université, concours : les matières proposées s\'adaptent, et tu peux en ajouter.',
                    enfants: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Niveau d'études",
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SelecteurNiveau(
                              valeur: etat.niveauEtudes,
                              onChanged: (n) async {
                                await context.read<AppState>().choisirNiveau(n);
                                await _profil.mettreAJourProfil({
                                  'niveauEtudes': n.name,
                                });
                              },
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Mes matières (${etat.matieres.length})',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context
                                      .read<AppState>()
                                      .reinitialiserMatieres(),
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Liste par défaut',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const MatieresEditables(compact: true),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    titre: 'Langues',
                    sousTitre:
                        'Les contenus écrits (quiz, fiches) ne sont disponibles qu\'en français ou anglais. Les podcasts le sont aussi en langues locales.',
                    enfants: [
                      _ChoixLangues(etat: etat, repository: _profil),
                      _LigneValeur(
                        "Langue de l'interface",
                        etat.langueInterface.nom,
                        onTap: () => ouvrirSelecteurLangue(context),
                      ),
                    ],
                  ),
                  _Section(
                    titre: 'Notifications',
                    enfants: [
                      _LigneSwitch(
                        'Rappel de série',
                        'Un rappel le soir si tu n\'as pas encore joué',
                        etat.notifStreak,
                        (v) => _togglePref(
                          context: context,
                          etat: etat,
                          repository: _profil,
                          cle: 'notifStreak',
                          nouvelleValeur: v,
                          lire: () => etat.notifStreak,
                          ecrire: (b) => etat.notifStreak = b,
                        ),
                      ),
                      _LigneSwitch(
                        'Nouveaux contenus',
                        'Quand un enseignant suivi publie',
                        etat.notifNouveauxContenus,
                        (v) => _togglePref(
                          context: context,
                          etat: etat,
                          repository: _profil,
                          cle: 'notifNouveauxContenus',
                          nouvelleValeur: v,
                          lire: () => etat.notifNouveauxContenus,
                          ecrire: (b) => etat.notifNouveauxContenus = b,
                        ),
                      ),
                      _LigneSwitch(
                        'Résultats et classement',
                        'Fin de série, position dans la classe',
                        etat.notifResultats,
                        (v) => _togglePref(
                          context: context,
                          etat: etat,
                          repository: _profil,
                          cle: 'notifResultats',
                          nouvelleValeur: v,
                          lire: () => etat.notifResultats,
                          ecrire: (b) => etat.notifResultats = b,
                        ),
                      ),
                    ],
                  ),
                  _Section(
                    titre: 'Hors ligne',
                    enfants: [
                      _LigneSwitch(
                        'Télécharger en Wi‑Fi seulement',
                        'Économise ton forfait data',
                        etat.telechargerWifiSeulement,
                        (v) => _togglePref(
                          context: context,
                          etat: etat,
                          repository: _profil,
                          cle: 'telechargerWifiSeulement',
                          nouvelleValeur: v,
                          lire: () => etat.telechargerWifiSeulement,
                          ecrire: (b) => etat.telechargerWifiSeulement = b,
                        ),
                      ),
                      _LigneSwitch(
                        'Lecture automatique des podcasts',
                        'Démarre quand la carte apparaît',
                        etat.lectureAutoPodcast,
                        (v) => _togglePref(
                          context: context,
                          etat: etat,
                          repository: _profil,
                          cle: 'lectureAutoPodcast',
                          nouvelleValeur: v,
                          lire: () => etat.lectureAutoPodcast,
                          ecrire: (b) => etat.lectureAutoPodcast = b,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Stockage utilisé',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${etat.stockageHorsLigneMo} Mo',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.texteSecondaire,
                                  ),
                                ),
                              ],
                            ),
                            if (_erreurStockage != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                _erreurStockage!,
                                style: const TextStyle(
                                  color: AppTheme.rougeFonce,
                                ),
                              ),
                              TextButton(
                                onPressed: _mesurerStockage,
                                child: const Text('Réessayer'),
                              ),
                            ],
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: etat.stockageHorsLigneMo == 0
                                  ? null
                                  : () async {
                                      await context
                                          .read<AppState>()
                                          .viderStockage(_stockage);
                                      await _mesurerStockage();
                                    },
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                              ),
                              child: const Text(
                                'Libérer l’espace (retire les fichiers de cache)',
                              ),
                            ),
                            const Divider(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _nbPodcasts == 0
                                      ? 'Podcasts téléchargés'
                                      : 'Podcasts téléchargés ($_nbPodcasts)',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _formatOctets(_octetsPodcasts),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.texteSecondaire,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: _nbPodcasts == 0
                                  ? null
                                  : _supprimerPodcasts,
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                              ),
                              child: const Text(
                                'Supprimer tous les podcasts téléchargés',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const _Section(
                    titre: 'Aide',
                    enfants: [_LigneValeur('Version', '1.0.0')],
                  ),
                  const SizedBox(height: 8),
                  KlemiBoutonSecondaire(
                    libelle: 'Se déconnecter',
                    icone: Icons.logout,
                    onPressed: _deconnecter,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogueEditionChamp extends StatefulWidget {
  final String titre;
  final String cle;
  final String valeur;
  final ProfileRepository repository;

  const _DialogueEditionChamp({
    required this.titre,
    required this.cle,
    required this.valeur,
    required this.repository,
  });

  @override
  State<_DialogueEditionChamp> createState() => _DialogueEditionChampState();
}

class _DialogueEditionChampState extends State<_DialogueEditionChamp> {
  late final TextEditingController _controleur;

  @override
  void initState() {
    super.initState();
    _controleur = TextEditingController(text: widget.valeur);
  }

  @override
  void dispose() {
    _controleur.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final nouveau = _controleur.text.trim();
    if (widget.cle == 'nom' && nouveau.isEmpty) return;
    final enregistre = await widget.repository.mettreAJourProfil({
      widget.cle: nouveau,
    });
    if (!mounted) return;
    if (enregistre) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.repository.derniereErreur?.message ??
                'Impossible d’enregistrer la modification.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.titre),
    content: TextField(
      controller: _controleur,
      autofocus: true,
      decoration: InputDecoration(labelText: widget.titre),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Annuler'),
      ),
      TextButton(onPressed: _enregistrer, child: const Text('Enregistrer')),
    ],
  );
}

/// Met à jour une préférence boolean optimiste : flip local immédiat, PATCH
/// backend en arrière-plan, rollback + snackbar si l'appel échoue.
Future<void> _togglePref({
  required BuildContext context,
  required AppState etat,
  required ProfileRepository repository,
  required String cle,
  required bool nouvelleValeur,
  required bool Function() lire,
  required void Function(bool) ecrire,
}) async {
  final ancienne = lire();
  etat.majPreference(() => ecrire(nouvelleValeur));
  final ok = await repository.mettreAJourPreference(
    patch: {cle: nouvelleValeur},
    appliquerLocal: () {},
    rollbackLocal: () {
      etat.majPreference(() => ecrire(ancienne));
    },
  );
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Impossible d\'enregistrer la préférence. Réessaie plus tard.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Deux pickers langue distincts (plan Phase 2) :
/// - Lecture (fr/en) : gouverne le feed écrit et les générations quiz/fiche.
///   Un changement réel est confirmé par une dialog + invalidation du feed.
/// - Écoute (5 langues) : gouverne podcasts. Pas de confirmation, moins d'impact.
class _ChoixLangues extends StatelessWidget {
  final AppState etat;
  final ProfileRepository repository;
  const _ChoixLangues({required this.etat, required this.repository});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Langue de lecture',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Quiz, fiches, flashcards, carte mentale.',
            style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final l in languesLecture)
                _ChipLangue(
                  langue: l,
                  selectionnee: etat.langue.id == l.id,
                  onTap: () => _demanderChangementLecture(context, l),
                ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Langue d\'écoute',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Podcasts : français, anglais, bamanankan, soso, pular.',
            style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final l in languesAudio)
                _ChipLangue(
                  langue: l,
                  selectionnee: etat.langueAudio.id == l.id,
                  onTap: () => _changerLangueAudio(context, l),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _demanderChangementLecture(
    BuildContext context,
    Langue nouvelle,
  ) async {
    if (etat.langue.id == nouvelle.id) return;
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Lire en ${nouvelle.nom} ?'),
        content: Text(
          'Les nouveaux contenus écrits (quiz, fiches) seront générés en ${nouvelle.nom}. '
          'Les contenus existants restent visibles dans ta bibliothèque.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    if (confirme != true) return;
    if (!context.mounted) return;

    await context.read<AppState>().choisirLangue(nouvelle);
    // Invalider le feed pour recharger dans la nouvelle langue au prochain mount.
    FeedRepository.instance.invaliderTout();
    // Best-effort PATCH backend (silencieux si échec — resync au prochain /me).
    unawaited(repository.mettreAJourProfil({'langue': nouvelle.id}));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Tes prochains contenus écrits seront en ${nouvelle.nom}.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _changerLangueAudio(
    BuildContext context,
    Langue nouvelle,
  ) async {
    if (etat.langueAudio.id == nouvelle.id) return;
    await context.read<AppState>().choisirLangueAudio(nouvelle);
    FeedRepository.instance.invaliderTout();
    unawaited(repository.mettreAJourProfil({'langueAudio': nouvelle.id}));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Tes prochains podcasts seront en ${nouvelle.nom}.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _ChipLangue extends StatelessWidget {
  final Langue langue;
  final bool selectionnee;
  final VoidCallback onTap;
  const _ChipLangue({
    required this.langue,
    required this.selectionnee,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(langue.nom),
      selected: selectionnee,
      onSelected: (_) => onTap(),
      selectedColor: AppTheme.navy,
      backgroundColor: AppTheme.beige,
      showCheckmark: false,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: selectionnee ? AppTheme.blanc : AppTheme.navy,
        fontFamilyFallback: AppTheme.famillesSecours,
      ),
      side: BorderSide(color: selectionnee ? AppTheme.navy : AppTheme.bordure),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );
  }
}

class _ErreurProfil extends StatelessWidget {
  final String message;
  final VoidCallback onPressed;
  const _ErreurProfil({required this.message, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        children: [
          Text(message, style: const TextStyle(color: AppTheme.rougeFonce)),
          TextButton(
            key: const Key('parametres-profil-reessayer'),
            onPressed: onPressed,
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String titre;
  final String? sousTitre;
  final List<Widget> enfants;
  const _Section({required this.titre, this.sousTitre, required this.enfants});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          if (sousTitre != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                sousTitre!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.texteSecondaire,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.blanc,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.bordure),
            ),
            child: Column(
              children: [
                for (var i = 0; i < enfants.length; i++) ...[
                  enfants[i],
                  if (i < enfants.length - 1)
                    const Divider(height: 1, indent: 14, endIndent: 14),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LigneValeur extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback? onTap;
  const _LigneValeur(this.libelle, this.valeur, {this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                libelle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (valeur.isNotEmpty)
              Flexible(
                child: Text(
                  valeur,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.texteSecondaire,
                    fontFamilyFallback: AppTheme.famillesSecours,
                  ),
                ),
              ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppTheme.texteDiscret,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LigneSwitch extends StatelessWidget {
  final String libelle;
  final String detail;
  final bool valeur;
  final ValueChanged<bool> onChanged;
  const _LigneSwitch(this.libelle, this.detail, this.valeur, this.onChanged);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  libelle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.texteSecondaire,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: valeur,
            onChanged: onChanged,
            activeThumbColor: AppTheme.navy,
            activeTrackColor: AppTheme.bleu,
          ),
        ],
      ),
    );
  }
}
