import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../Models/feed_item.dart';
import '../Models/social.dart';
import '../Providers/app_state.dart';
import '../Providers/job_tracker_provider.dart';
import '../Repositories/feed_repository.dart';
import '../Repositories/reprise_repository.dart';
import '../Services/historique_consultation.dart';
import '../Services/mobile_feed_api.dart';
import '../Services/mobile_resume_api.dart';
import '../Services/push_router.dart';
import '../Widgets/barre_navigation.dart';
import '../Widgets/job_processing_tracker.dart';
import 'Creer/creer_page.dart';
import 'Explorer/explorer_page.dart';
import 'Feed/feed_page.dart';
import 'Profil/profil_page.dart';
import 'Social/commentaires_sheet.dart';

/// Coque de l'application connectée : barre du bas à 5 onglets.
class AppShell extends StatefulWidget {
  final SuiviJobsProvider? suiviJobs;
  const AppShell({super.key, this.suiviJobs});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  OngletApp _onglet = OngletApp.feed;
  final _ouverture = ValueNotifier<ContenuResume?>(null);
  final _historiqueConsultation = HistoriqueConsultation();
  late final MobileResumeApi _resumeApi = MobileResumeApi();
  late final RepriseRepository _reprise = RepriseRepository(
    api: _resumeApi,
    historique: _historiqueConsultation,
  );
  AppState? _etatEcoute;
  late final SuiviJobsProvider _suivi;

  @override
  void initState() {
    super.initState();
    _suivi = widget.suiviJobs ?? SuiviJobsProvider();
    _suivi.onComplete = _surCompletion;
    unawaited(_suivi.demarrer());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final etat = context.read<AppState>();
    // On ne s'abonne qu'une seule fois — Provider peut rappeler plusieurs
    // fois le didChangeDependencies selon le cycle des parents.
    if (_etatEcoute != etat) {
      _etatEcoute?.intentPush.removeListener(_consommerIntent);
      _etatEcoute = etat;
      unawaited(etat.synchroniserSuivis().catchError((_) {}));
      etat.intentPush.addListener(_consommerIntent);
      // Si un intent a été posé avant notre abonnement (cold start), on le
      // traite maintenant.
      if (etat.intentPush.value != null) _consommerIntent();
    }
  }

  @override
  void dispose() {
    _etatEcoute?.intentPush.removeListener(_consommerIntent);
    _suivi.onComplete = null;
    _suivi.dispose();
    _ouverture.dispose();
    super.dispose();
  }

  void _surCompletion(JobSuivi job) {
    unawaited(_actualiserApresCompletion(job));
  }

  Future<void> _actualiserApresCompletion(JobSuivi job) async {
    final repo = FeedRepository.instance;
    final etat = _etatEcoute;
    try {
      await repo.rafraichir(
        TabFeed.pourToi,
        lang: etat?.langue.id,
        langAudio: etat?.langueAudio.id,
      );
    } catch (_) {
      // Le statut de succès reste disponible et le contenu peut être rouvert.
    }
    final item = job.item;
    if (item != null && mounted) {
      repo.insererContenu(item);
    }
  }

  Future<void> _ouvrirJob(JobSuivi job) async {
    if (mounted) setState(() => _onglet = OngletApp.feed);
    final repo = FeedRepository.instance;
    var item = job.item;
    if (item != null) {
      repo.insererContenu(item);
      _ouvrirItem(item);
      return;
    }
    final id = job.contenuId;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Le contenu n’est pas encore disponible. Réessaie dans un instant.',
          ),
        ),
      );
      return;
    }
    _ouverture.value = ContenuResume(
      id: id,
      type: TypeContenu.values.byName(job.reference.type.name),
      titre: job.reference.titre,
      meta: '',
      createurId: '',
      publieLe: DateTime.now(),
    );
  }

  void _ouvrirItem(FeedItem item, {String createurId = ''}) {
    _ouverture.value = ContenuResume(
      id: item.id,
      type: item.type,
      titre: item.titre,
      meta: '',
      createurId: createurId,
      publieLe: DateTime.now(),
    );
  }

  /// Traite un intent de deep-link push posé par `MyApp._surMessageTappe`.
  Future<void> _consommerIntent() async {
    final etat = _etatEcoute;
    if (etat == null) return;
    final decision = etat.intentPush.value;
    if (decision == null) return;
    etat.intentPush.value =
        null; // consomme AVANT l'appel async pour éviter la double-exécution

    final id = decision.contentId;
    if (id == null) return;

    // 1) Switch sur l'onglet feed pour que l'utilisateur voie bien l'item.
    if (mounted) setState(() => _onglet = OngletApp.feed);

    // 2) Assure la présence de l'item dans le cache du feed. Retourne
    // null si l'API échoue ou si le contenu a été supprimé — on arrête
    // alors proprement sans crasher.
    final item = await FeedRepository.instance.assurerContenu(id);
    if (!mounted || item == null) return;

    // 3) Déclenche le scroll vers l'item depuis `FeedPage.ouvrir`.
    _ouvrirItem(item, createurId: decision.creatorId ?? '');

    // 4) Si la destination demande les commentaires, ouvrir la sheet
    // par-dessus. On passe `contentId` pour que `commentaires_sheet` fetch
    // les vrais commentaires.
    if (decision.destination == DestinationPush.commentaires) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ouvrirCommentaires(
          context,
          titre: item.titre,
          contentId: id,
          type: item.type,
        );
      });
    }
  }

  /// Ouvre un contenu dans le feed depuis un autre onglet (Explorer…).
  void _ouvrirDansFeed(ContenuResume c) {
    setState(() => _onglet = OngletApp.feed);
    _ouverture.value = c;
    unawaited(_historiqueConsultation.noter(c));
    unawaited(_resumeApi.enregistrerVue(type: c.type, contenuId: c.id));
    unawaited(_reprise.charger());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _onglet.index,
            children: [
              SafeArea(bottom: false, child: FeedPage(ouverture: _ouverture)),
              ExplorerPage(onOuvrir: _ouvrirDansFeed, reprise: _reprise),
              CreerPage(
                onJobCree: (job) => unawaited(_suivi.ajouter(job)),
                onGenere: () => setState(() => _onglet = OngletApp.feed),
              ),
              ProfilPage(ouvrirBiblio: true, onOuvrir: _ouvrirDansFeed),
              ProfilPage(onOuvrir: _ouvrirDansFeed),
            ],
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: JobProcessingTracker(suivi: _suivi, onOuvrir: _ouvrirJob),
          ),
        ],
      ),
      bottomNavigationBar: BarreNavigation(
        actif: _onglet,
        onChanged: (o) => setState(() => _onglet = o),
      ),
    );
  }
}
