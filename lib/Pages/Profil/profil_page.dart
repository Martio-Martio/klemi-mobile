import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Repositories/bibliotheque_repository.dart';
import '../../Repositories/profile_repository.dart';
import '../../Services/profile_api.dart';
import '../../Services/telechargements_podcast.dart';
import '../../Widgets/klemi_widgets.dart';
import '../Social/notifications_page.dart';
import 'forfaits_page.dart';
import 'parametres_page.dart';

/// 3.2 · Profil, bibliothèque réelle et certificats.
class ProfilPage extends StatefulWidget {
  final bool ouvrirBiblio;
  final ProfileRepository? repository;
  final BibliothequeRepository? bibliotheque;
  final ValueChanged<ContenuResume>? onOuvrir;

  const ProfilPage({
    super.key,
    this.ouvrirBiblio = false,
    this.repository,
    this.bibliotheque,
    this.onOuvrir,
  });

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage> {
  int _filtre = 0;
  late final ProfileRepository _profil =
      widget.repository ?? ProfileRepository.instance;
  late final BibliothequeRepository _biblio =
      widget.bibliotheque ?? BibliothequeRepository.instance;

  @override
  void initState() {
    super.initState();
    final etat = context.read<AppState>();
    unawaited(_profil.charger(etat));
    unawaited(_profil.chargerCertificats());
    unawaited(_biblio.amorcer());
  }

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    return AnimatedBuilder(
      animation: Listenable.merge([_profil, _biblio]),
      builder: (context, _) {
        // Un podcast téléchargé localement compte aussi comme « hors ligne »
        // même si le serveur ne l'a pas encore marqué comme tel.
        final idsHorsLigne = TelechargementsPodcast.instance.idsTelechargesSync;
        final items = _biblio.entrees
            .where((entree) =>
                _filtre == 0 ||
                entree.disponibleHorsLigne ||
                idsHorsLigne.contains(entree.item.id))
            .toList();
        return SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _entete(context, etat),
                if (!widget.ouvrirBiblio) ...[
                  const SizedBox(height: 12),
                  _blocProfil(etat),
                  if (etat.profilCharge) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            '${etat.serieJours} j',
                            'série en cours',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: _Stat('${etat.points}', 'points')),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Stat(
                            _profil.chargementCertificats
                                ? '…'
                                : '${_profil.totalCertificats}',
                            'certificats',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _blocForfait(context, etat),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Ma bibliothèque',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      _filtres(),
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerRight, child: _filtres()),
                ],
                const SizedBox(height: 10),
                ..._contenuBibliotheque(items),
                if (!widget.ouvrirBiblio) ..._certificats(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _entete(BuildContext context, AppState etat) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          widget.ouvrirBiblio ? 'Ma bibliothèque' : 'Mon espace',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => Navigator.of(
                context,
              ).push(routeGlissante(const NotificationsPage())),
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.blanc,
                side: const BorderSide(color: AppTheme.bordure),
              ),
              icon: Badge(
                isLabelVisible: etat.notificationsNonLues > 0,
                label: Text('${etat.notificationsNonLues}'),
                backgroundColor: AppTheme.rougeFonce,
                child: const Icon(
                  Icons.notifications_none,
                  color: AppTheme.navy,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Paramètres',
              onPressed: () => Navigator.of(
                context,
              ).push(routeGlissante(const ParametresPage())),
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.blanc,
                side: const BorderSide(color: AppTheme.bordure),
              ),
              icon: const Icon(Icons.settings_outlined, color: AppTheme.navy),
            ),
          ],
        ),
      ],
    );
  }

  Widget _blocProfil(AppState etat) {
    if (!etat.profilCharge) {
      if (_profil.derniereErreur != null) {
        return _Erreur(
          message: _profil.derniereErreur!.message,
          cle: 'profil-reessayer',
          onPressed: () => _profil.charger(etat),
        );
      }
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      children: [
        if (_profil.derniereErreur != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Erreur(
              message: _profil.derniereErreur!.message,
              cle: 'profil-reessayer',
              onPressed: () => _profil.charger(etat),
            ),
          ),
        Row(
          children: [
            etat.initiales.isEmpty
                ? const CircleAvatar(
                    radius: 32,
                    backgroundColor: AppTheme.bleu,
                    child: Icon(Icons.person_outline, color: AppTheme.navy),
                  )
                : Avatar(
                    initiales: etat.initiales,
                    couleur: AppTheme.bleu,
                    taille: 64,
                  ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    etat.nom,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFamilyFallback: AppTheme.famillesSecours,
                    ),
                  ),
                  if (etat.classe.isNotEmpty || etat.etablissement.isNotEmpty)
                    Text(
                      [
                        etat.classe,
                        etat.etablissement,
                      ].where((valeur) => valeur.isNotEmpty).join(' · '),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.texteSecondaire,
                        fontFamilyFallback: AppTheme.famillesSecours,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      _ChipLangue(etat.langue.code, true),
                      _ChipLangue(etat.langueAudio.code, false),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _blocForfait(BuildContext context, AppState etat) {
    final quotas = etat.quotasGeneration;
    return CarteBlanche(
      couleurBordure: AppTheme.bleu,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  etat.forfait.isEmpty
                      ? 'Forfait non chargé'
                      : 'Klemi ${etat.forfait}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (quotas.isNotEmpty)
                  Text(
                    'Quiz ${quotas[TypeContenu.quiz]?.restantes ?? 0} · '
                    'Fiches ${quotas[TypeContenu.fiche]?.restantes ?? 0} · '
                    'Podcasts ${quotas[TypeContenu.podcast]?.restantes ?? 0}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.texteSecondaire,
                    ),
                  ),
              ],
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(
              context,
            ).push(routeGlissante(const ForfaitsPage())),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.bleu,
              foregroundColor: AppTheme.navy,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Voir les forfaits',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _contenuBibliotheque(List<EntreeBiblio> items) {
    return [
      if (_biblio.enChargement && items.isEmpty)
        const Center(child: CircularProgressIndicator()),
      if (_biblio.erreur != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _Erreur(
            message: _biblio.erreur!.message,
            cle: 'bibliotheque-reessayer',
            onPressed: _biblio.rafraichir,
          ),
        ),
      if (!_biblio.enChargement && items.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text(
            'Aucun contenu sauvegardé dans cette vue.',
            style: TextStyle(color: AppTheme.texteSecondaire),
          ),
        ),
      for (final entree in items) ...[
        _LigneBiblio(
          entree,
          onTap: widget.onOuvrir == null
              ? null
              : () => widget.onOuvrir!(_resume(entree.item)),
        ),
        const SizedBox(height: 10),
      ],
      if (_biblio.chargementPlus)
        const Center(child: CircularProgressIndicator())
      else if (_biblio.curseurSuivant != null)
        Center(
          child: TextButton(
            onPressed: _biblio.pageSuivante,
            child: const Text('Charger plus'),
          ),
        ),
    ];
  }

  List<Widget> _certificats() {
    return [
      const SizedBox(height: 12),
      const Text(
        'Mes certificats',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      if (_profil.chargementCertificats)
        const Center(child: CircularProgressIndicator()),
      if (_profil.erreurCertificats != null)
        _Erreur(
          message: _profil.erreurCertificats!.message,
          cle: 'certificats-reessayer',
          onPressed: _profil.chargerCertificats,
        ),
      if (!_profil.chargementCertificats &&
          _profil.erreurCertificats == null &&
          _profil.certificats.isEmpty)
        const Text(
          'Aucun certificat obtenu pour le moment.',
          style: TextStyle(color: AppTheme.texteSecondaire),
        ),
      for (final certificat in _profil.certificats)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _LigneCertificat(certificat),
        ),
    ];
  }

  ContenuResume _resume(FeedItem item) => ContenuResume(
    id: item.id,
    type: item.type,
    titre: item.titre,
    meta: '',
    createurId: item.auteur.id,
    createurPseudo: item.auteur.pseudo,
    publieLe: item.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
  );

  Widget _filtres() {
    Widget chip(String libelle, int index) => ChoiceChip(
      label: Text(libelle),
      selected: _filtre == index,
      onSelected: (_) => setState(() => _filtre = index),
      selectedColor: AppTheme.bleu,
      backgroundColor: AppTheme.blanc,
      showCheckmark: false,
      labelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppTheme.navy,
      ),
      side: BorderSide(
        color: _filtre == index ? AppTheme.bleu : AppTheme.bordure,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      visualDensity: VisualDensity.compact,
    );
    return Wrap(spacing: 6, children: [chip('Tout', 0), chip('Hors ligne', 1)]);
  }
}

class _ChipLangue extends StatelessWidget {
  final String code;
  final bool actif;
  const _ChipLangue(this.code, this.actif);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: actif ? AppTheme.bleu : AppTheme.blanc,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: actif ? AppTheme.bleu : AppTheme.bordure),
      ),
      child: Text(
        code,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _LigneBiblio extends StatelessWidget {
  final EntreeBiblio entree;
  final VoidCallback? onTap;
  const _LigneBiblio(this.entree, {this.onTap});

  @override
  Widget build(BuildContext context) {
    final item = entree.item;
    final (icone, couleur, detail) = switch (item) {
      QuizItem quiz => (
        Icons.help_outline,
        AppTheme.orange,
        'Quiz · ${quiz.total} questions · ${quiz.langue.toUpperCase()}',
      ),
      FicheItem fiche => (
        Icons.description_outlined,
        AppTheme.vert,
        'Fiche · ${fiche.dureeLectureMin} min · ${fiche.langue.toUpperCase()}',
      ),
      PodcastItem podcast => (
        Icons.mic_none,
        AppTheme.bleu,
        'Podcast · ${podcast.dureeSec ~/ 60} min · ${podcast.langue.toUpperCase()}',
      ),
      _ => (Icons.article_outlined, AppTheme.sable, item.type.name),
    };
    return CarteBlanche(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusCarte),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: couleur,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icone, size: 20, color: AppTheme.navy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontFamilyFallback: AppTheme.famillesSecours,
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
              if (entree.disponibleHorsLigne)
                const Text(
                  'Hors ligne',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.vertFonce,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LigneCertificat extends StatelessWidget {
  final Certificat certificat;
  const _LigneCertificat(this.certificat);

  @override
  Widget build(BuildContext context) {
    return CarteBlanche(
      padding: EdgeInsets.zero,
      child: Material(
        color: AppTheme.blanc,
        borderRadius: BorderRadius.circular(AppTheme.radiusCarte),
        child: ListTile(
          leading: const Icon(
            Icons.workspace_premium_outlined,
            color: AppTheme.bleuFonce,
          ),
          title: Text(
            certificat.titre,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          subtitle: Text(
            '${certificat.organisation} · ${certificat.reference}',
            style: const TextStyle(
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          trailing: const Icon(Icons.download_outlined),
          onTap: certificat.urlTelechargement.isEmpty
              ? null
              : () => launchUrl(
                  Uri.parse(certificat.urlTelechargement),
                  mode: LaunchMode.externalApplication,
                ),
        ),
      ),
    );
  }
}

class _Erreur extends StatelessWidget {
  final String message;
  final String cle;
  final VoidCallback onPressed;
  const _Erreur({
    required this.message,
    required this.cle,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return CarteBlanche(
      couleurBordure: AppTheme.rouge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: const TextStyle(
              color: AppTheme.rougeFonce,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          TextButton(
            key: Key(cle),
            onPressed: onPressed,
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String valeur;
  final String libelle;
  const _Stat(this.valeur, this.libelle);

  @override
  Widget build(BuildContext context) {
    return CarteBlanche(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valeur,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            libelle,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.texteSecondaire,
            ),
          ),
        ],
      ),
    );
  }
}
