import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../Configuration/app_theme.dart';
import '../Models/feed_item.dart';
import '../Models/social.dart';
import '../Pages/Social/profil_createur_page.dart';
import '../Providers/app_state.dart';
import '../Services/api_exception.dart';
import '../Services/social_api.dart';
import 'klemi_widgets.dart';

/// Gabarit commun des cartes du feed : contenu au centre, rail d'actions à
/// droite, légende de l'auteur et poignée « glisse vers le haut » en bas.
class CarteFeed extends StatelessWidget {
  final FeedItem item;
  final Widget contenu;
  final String prochain; // libellé du contenu suivant (« Fiche de révision »)
  final List<ActionRail> actions;
  final Color couleurAccent;
  final VoidCallback? onProchain;

  const CarteFeed({
    super.key,
    required this.item,
    required this.contenu,
    required this.prochain,
    required this.actions,
    required this.couleurAccent,
    this.onProchain,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 84, 8),
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.of(context).size.height * 0.5,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [contenu],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 84, 10),
              child: _Legende(item: item, couleurAccent: couleurAccent),
            ),
            InkWell(
              key: const Key('poignee-prochain'),
              onTap: onProchain,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.keyboard_arrow_up,
                      size: 16,
                      color: AppTheme.texteDiscret,
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        onProchain == null
                            ? 'Glisse vers le haut · $prochain'
                            : prochain.startsWith('Retour')
                                ? prochain
                                : 'Glisse vers le haut · $prochain',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.texteDiscret,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        Positioned(
          right: 8,
          bottom: 120,
          child: _Rail(item: item, actions: actions),
        ),
      ],
    );
  }
}

class ActionRail {
  final IconData icone;
  final String libelle;
  final VoidCallback? onTap;
  const ActionRail(this.icone, this.libelle, {this.onTap});
}

enum _BadgeSuivre { aSuivre, transition, suivi }

class _Rail extends StatefulWidget {
  final FeedItem item;
  final List<ActionRail> actions;
  const _Rail({required this.item, required this.actions});

  @override
  State<_Rail> createState() => _RailState();
}

class _RailState extends State<_Rail> {
  bool _afficheCoche = false;
  bool _enCours = false;
  Timer? _timerCoche;
  late final SocialApi _api = SocialApi();

  @override
  void dispose() {
    _timerCoche?.cancel();
    super.dispose();
  }

  void _ouvrirProfil() {
    final auteur = widget.item.auteur;
    if (auteur.id.isEmpty) return;
    Navigator.of(context).push(
      routeGlissante(
        ProfilCreateurPage(
          createur: Createur(
            id: auteur.id,
            pseudo: auteur.pseudo,
            nom: auteur.pseudo,
            etablissement: auteur.etablissement,
            initiales: auteur.initiales,
            abonnes: 0,
            contenus: 0,
            bio: '',
          ),
        ),
      ),
    );
  }

  Future<void> _suivreRapide() async {
    final auteur = widget.item.auteur;
    if (auteur.id.isEmpty || _enCours) return;
    final etat = context.read<AppState>();
    if (etat.suit(auteur.id)) return;
    setState(() {
      _enCours = true;
      _afficheCoche = true;
    });
    etat.definirSuivi(auteur.id, true);
    _timerCoche?.cancel();
    _timerCoche = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _afficheCoche = false);
    });
    try {
      await _api.follow(auteur.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      etat.definirSuivi(auteur.id, false);
      setState(() => _afficheCoche = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Impossible de suivre ${auteur.pseudo} (${e.statusCode}).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      etat.definirSuivi(auteur.id, false);
      setState(() => _afficheCoche = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Impossible de suivre ${auteur.pseudo}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _demanderUnfollow() async {
    final auteur = widget.item.auteur;
    if (auteur.id.isEmpty || _enCours) return;
    final confirmer = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ne plus suivre ${auteur.pseudo} ?'),
        content: const Text(
          'Tu ne verras plus ses nouveaux contenus dans ton feed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ne plus suivre'),
          ),
        ],
      ),
    );
    if (confirmer != true || !mounted) return;
    final etat = context.read<AppState>();
    setState(() => _enCours = true);
    etat.definirSuivi(auteur.id, false);
    try {
      await _api.unfollow(auteur.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      etat.definirSuivi(auteur.id, true); // rollback
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Impossible de ne plus suivre ${auteur.pseudo} (${e.statusCode}).',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      etat.definirSuivi(auteur.id, true); // rollback
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Impossible de ne plus suivre ${auteur.pseudo}.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auteur = widget.item.auteur;
    AppState? etat;
    try {
      etat = context.watch<AppState>();
    } catch (_) {
      etat = null;
    }
    final suivi =
        etat != null && auteur.id.isNotEmpty && etat.suit(auteur.id);
    final estMoi =
        etat != null && etat.monId.isNotEmpty && auteur.id == etat.monId;
    final montrerBadge = auteur.id.isNotEmpty && !estMoi;
    final badge = _afficheCoche
        ? _BadgeSuivre.transition
        : suivi
        ? _BadgeSuivre.suivi
        : _BadgeSuivre.aSuivre;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 52,
          height: 56,
          child: Stack(
            alignment: Alignment.topCenter,
            clipBehavior: Clip.none,
            children: [
              Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('rail-avatar'),
                  onTap: auteur.id.isEmpty ? null : _ouvrirProfil,
                  child: Avatar(
                    initiales: auteur.initiales,
                    taille: 46,
                    bordure: true,
                  ),
                ),
              ),
              if (montrerBadge)
                Positioned(
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: switch (badge) {
                      _BadgeSuivre.aSuivre => _suivreRapide,
                      _BadgeSuivre.suivi => _demanderUnfollow,
                      _BadgeSuivre.transition => null,
                    },
                    child: Tooltip(
                      message: switch (badge) {
                        _BadgeSuivre.aSuivre => 'Suivre ${auteur.pseudo}',
                        _BadgeSuivre.transition => 'Suivi',
                        _BadgeSuivre.suivi => 'Tu suis — appuie pour arrêter',
                      },
                      child: Container(
                        width: badge == _BadgeSuivre.suivi ? 17 : 20,
                        height: badge == _BadgeSuivre.suivi ? 17 : 20,
                        decoration: BoxDecoration(
                          color: badge == _BadgeSuivre.aSuivre
                              ? AppTheme.navy
                              : AppTheme.vert,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.blanc, width: 2),
                        ),
                        child: Icon(
                          badge == _BadgeSuivre.aSuivre
                              ? Icons.add
                              : Icons.check,
                          size: badge == _BadgeSuivre.suivi ? 10 : 12,
                          color: AppTheme.blanc,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final a in widget.actions) ...[
          _BoutonRail(action: a),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _BoutonRail extends StatelessWidget {
  final ActionRail action;
  const _BoutonRail({required this.action});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: action.onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 56,
        height: 60,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(action.icone, size: 24, color: AppTheme.navy),
            const SizedBox(height: 2),
            Text(
              action.libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legende extends StatelessWidget {
  final FeedItem item;
  final Color couleurAccent;
  const _Legende({required this.item, required this.couleurAccent});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            style: const TextStyle(
              fontSize: 15,
              color: AppTheme.navy,
              fontFamily: 'Lato',
            ),
            children: [
              TextSpan(
                text: item.auteur.pseudo,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              TextSpan(
                text: ' · ${item.auteur.etablissement}',
                style: const TextStyle(color: AppTheme.texteSecondaire),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          item.legende,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: AppTheme.texteCorps,
          ),
        ),
        if (item.hashtags.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              for (final h in item.hashtags)
                Text(
                  h,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.orangeFonce,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

String formatCompteur(int n) {
  if (n >= 1000) {
    final k = n / 1000;
    return '${k.toStringAsFixed(k.truncateToDouble() == k ? 0 : 1).replaceAll('.', ',')} k';
  }
  return '$n';
}
