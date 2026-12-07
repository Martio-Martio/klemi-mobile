import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/feed_item.dart';
import '../../Models/social.dart';
import '../../Providers/app_state.dart';
import '../../Services/api_exception.dart';
import '../../Services/social_api.dart';
import '../../Widgets/klemi_widgets.dart';

/// Feuille de commentaires d'un contenu du feed.
Future<void> ouvrirCommentaires(
  BuildContext context, {
  String? titre,
  required String contentId,
  required TypeContenu type,
  SocialApi? api,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.beige,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CommentairesSheet(
      titre: titre,
      contentId: contentId,
      type: type,
      api: api,
    ),
  );
}

class _CommentairesSheet extends StatefulWidget {
  final String? titre;
  final String contentId;
  final TypeContenu type;
  final SocialApi? api;
  const _CommentairesSheet({
    this.titre,
    required this.contentId,
    required this.type,
    this.api,
  });

  @override
  State<_CommentairesSheet> createState() => _CommentairesSheetState();
}

class _CommentairesSheetState extends State<_CommentairesSheet> {
  List<Commentaire> _liste = const [];
  int _total = 0;
  final _saisie = TextEditingController();
  final _focus = FocusNode();
  bool _chargement = true;
  bool _envoi = false;
  String? _erreur;
  String? _curseur;
  bool _chargementPlus = false;
  Commentaire? _repondA;
  final Map<String, List<Commentaire>> _reponses = {};
  final Set<String> _repliesOuvertes = {};
  final Set<String> _chargeantReplies = {};

  late final SocialApi _api = widget.api ?? SocialApi();

  @override
  void initState() {
    super.initState();
    _chargerPage();
  }

  @override
  void dispose() {
    _saisie.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _chargerPage() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final page = await _api.listComments(widget.contentId, type: widget.type);
      if (!mounted) return;
      setState(() {
        _liste = page.commentaires;
        _total = page.total;
        _curseur = page.curseurSuivant;
        _chargement = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = e.message;
        _chargement = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erreur = 'Une erreur inattendue est survenue.';
        _chargement = false;
      });
    }
  }

  Future<void> _chargerPlus() async {
    final curseur = _curseur;
    if (curseur == null || _chargementPlus) return;
    setState(() => _chargementPlus = true);
    try {
      final page = await _api.listComments(
        widget.contentId,
        type: widget.type,
        cursor: curseur,
      );
      if (!mounted) return;
      setState(() {
        _liste = [..._liste, ...page.commentaires];
        _curseur = page.curseurSuivant;
        _chargementPlus = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _chargementPlus = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de charger la suite.')),
      );
    }
  }

  Future<void> _basculerReplies(Commentaire c) async {
    if (c.id.isEmpty) return;
    final ouvert = _repliesOuvertes.contains(c.id);
    if (ouvert) {
      setState(() => _repliesOuvertes.remove(c.id));
      return;
    }
    setState(() => _repliesOuvertes.add(c.id));
    if (_reponses.containsKey(c.id) || _chargeantReplies.contains(c.id)) return;
    setState(() => _chargeantReplies.add(c.id));
    try {
      final page = await _api.listReplies(c.id);
      if (!mounted) return;
      setState(() {
        _reponses[c.id] = page.commentaires;
        _chargeantReplies.remove(c.id);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _chargeantReplies.remove(c.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible de charger les réponses.')),
      );
    }
  }

  void _lancerReponse(Commentaire c) {
    setState(() => _repondA = c);
    _focus.requestFocus();
  }

  void _annulerReponse() {
    setState(() => _repondA = null);
  }

  Future<void> _toggleLike(Commentaire c) async {
    if (c.id.isEmpty) return;
    final etaitAime = c.likedByMe;
    final maj = c.copier(
      likedByMe: !etaitAime,
      likes: (c.likes + (etaitAime ? -1 : 1)).clamp(0, 1 << 31),
    );
    _remplacerCommentaire(c, maj);
    try {
      if (etaitAime) {
        await _api.unlikeComment(c.id);
      } else {
        await _api.likeComment(c.id);
      }
    } catch (_) {
      if (!mounted) return;
      _remplacerCommentaire(maj, c);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de mettre à jour le like pour le moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _remplacerCommentaire(Commentaire ancien, Commentaire maj) {
    setState(() {
      final parentId = ancien.parentId;
      if (parentId == null) {
        _liste = [
          for (final c in _liste) if (identique(c, ancien)) maj else c,
        ];
      } else {
        final liste = _reponses[parentId];
        if (liste == null) return;
        _reponses[parentId] = [
          for (final c in liste) if (identique(c, ancien)) maj else c,
        ];
      }
    });
  }

  bool identique(Commentaire a, Commentaire b) {
    if (a.id.isNotEmpty && b.id.isNotEmpty) return a.id == b.id;
    return identical(a, b);
  }

  Future<void> _envoyer() async {
    final t = _saisie.text.trim();
    if (t.isEmpty || _envoi) return;
    _saisie.clear();
    final id = widget.contentId;
    final etat = context.read<AppState>();
    final parent = _repondA;
    final local = Commentaire(
      contentId: id,
      contentType: widget.type,
      parentId: parent?.id,
      auteur: etat.nom.isEmpty ? 'Moi' : etat.nom,
      initiales: etat.initiales.isEmpty ? 'M' : etat.initiales,
      texte: t,
      createdAt: DateTime.now(),
    );
    setState(() {
      if (parent == null) {
        _liste = [..._liste, local];
        _total++;
      } else {
        final liste = _reponses[parent.id] ?? const [];
        _reponses[parent.id] = [...liste, local];
        _repliesOuvertes.add(parent.id);
        final majParent = parent.copier(nbReponses: parent.nbReponses + 1);
        _liste = [
          for (final c in _liste) if (c.id == parent.id) majParent else c,
        ];
        _repondA = majParent;
      }
      _envoi = true;
    });
    try {
      final confirme = await _api.postComment(
        id,
        t,
        type: widget.type,
        parentId: parent?.id,
      );
      if (!mounted) return;
      setState(() {
        if (parent == null) {
          _liste = [
            for (final c in _liste) if (identical(c, local)) confirme else c,
          ];
        } else {
          final liste = _reponses[parent.id] ?? const [];
          _reponses[parent.id] = [
            for (final c in liste) if (identical(c, local)) confirme else c,
          ];
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _retirerLocal(local, parent);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating),
      );
    } catch (_) {
      if (!mounted) return;
      _retirerLocal(local, parent);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Le commentaire n’a pas pu être publié.')),
      );
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  void _retirerLocal(Commentaire local, Commentaire? parent) {
    setState(() {
      if (parent == null) {
        _liste = _liste.where((c) => !identical(c, local)).toList();
        _total--;
      } else {
        final liste = _reponses[parent.id] ?? const [];
        _reponses[parent.id] = liste
            .where((c) => !identical(c, local))
            .toList();
        final majParent = parent.copier(
          nbReponses: (parent.nbReponses - 1).clamp(0, 1 << 31),
        );
        _liste = [
          for (final c in _liste) if (c.id == parent.id) majParent else c,
        ];
        _repondA = _repondA?.id == parent.id ? majParent : _repondA;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bas),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.bordurePointillee,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  Text(
                    '$_total commentaires',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 16,
                          color: AppTheme.vertFonce,
                        ),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            "Modérés par l'enseignant",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.texteSecondaire,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _corpsListe()),
            if (_repondA != null) _pillReponse(),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Avatar(
                    initiales: context.watch<AppState>().initiales.isEmpty
                        ? 'M'
                        : context.watch<AppState>().initiales,
                    couleur: AppTheme.bleu,
                    taille: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _saisie,
                      focusNode: _focus,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _envoyer(),
                      decoration: InputDecoration(
                        hintText: _repondA == null
                            ? 'Pose une question ou aide un camarade…'
                            : 'Réponds à ${_repondA!.auteur}…',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _envoyer,
                    style: IconButton.styleFrom(backgroundColor: AppTheme.navy),
                    icon: const Icon(
                      Icons.send,
                      size: 18,
                      color: AppTheme.blanc,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillReponse() {
    final c = _repondA!;
    return Container(
      color: AppTheme.blanc,
      padding: const EdgeInsets.fromLTRB(20, 8, 10, 8),
      child: Row(
        children: [
          const Icon(Icons.reply, size: 14, color: AppTheme.texteDiscret),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Réponse à ${c.auteur}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.texteSecondaire,
              ),
            ),
          ),
          InkWell(
            onTap: _annulerReponse,
            borderRadius: BorderRadius.circular(999),
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.close,
                size: 16,
                color: AppTheme.texteSecondaire,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _corpsListe() {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.bleu));
    }
    if (_erreur != null && _liste.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Impossible de charger les commentaires : ${_erreur!}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.texteSecondaire,
                ),
              ),
              TextButton(
                onPressed: _chargerPage,
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    if (_liste.isEmpty) {
      return const Center(
        child: Text(
          'Sois le premier à commenter.',
          style: TextStyle(fontSize: 13, color: AppTheme.texteSecondaire),
        ),
      );
    }
    final nbPlus = _curseur == null ? 0 : 1;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      itemCount: _liste.length + nbPlus,
      itemBuilder: (_, i) {
        if (i >= _liste.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: TextButton(
              onPressed: _chargementPlus ? null : _chargerPlus,
              child: Text(_chargementPlus ? 'Chargement…' : 'Voir plus'),
            ),
          );
        }
        final c = _liste[i];
        final ouvert = _repliesOuvertes.contains(c.id);
        final chargeant = _chargeantReplies.contains(c.id);
        final reponses = _reponses[c.id] ?? const <Commentaire>[];
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Ligne(
                c: c,
                onLike: () => _toggleLike(c),
                onRepondre: () => _lancerReponse(c),
              ),
              if (c.nbReponses > 0 || reponses.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 46, top: 6),
                  child: InkWell(
                    onTap: () => _basculerReplies(c),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 24,
                            child: Divider(
                              thickness: 1,
                              color: AppTheme.bordure,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ouvert
                                ? 'Masquer les réponses'
                                : 'Voir les ${c.nbReponses} réponse${c.nbReponses > 1 ? 's' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.texteSecondaire,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (ouvert) ...[
                if (chargeant)
                  const Padding(
                    padding: EdgeInsets.only(left: 46, top: 8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                for (final r in reponses)
                  Padding(
                    padding: const EdgeInsets.only(left: 46, top: 10),
                    child: _Ligne(
                      c: r,
                      reponse: true,
                      onLike: () => _toggleLike(r),
                      onRepondre: null,
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Ligne extends StatelessWidget {
  final Commentaire c;
  final bool reponse;
  final VoidCallback? onLike;
  final VoidCallback? onRepondre;
  const _Ligne({
    required this.c,
    this.reponse = false,
    this.onLike,
    this.onRepondre,
  });

  @override
  Widget build(BuildContext context) {
    final tailleAvatar = reponse ? 28.0 : 36.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Avatar(
          initiales: c.initiales,
          taille: tailleAvatar,
          couleur: c.enseignant ? AppTheme.orange : AppTheme.vert,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      c.auteur,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (c.enseignant) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.orange,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Enseignant',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    c.ilYA,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.texteDiscret,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(c.texte, style: const TextStyle(fontSize: 14, height: 1.4)),
              const SizedBox(height: 4),
              Row(
                children: [
                  InkWell(
                    onTap: onLike,
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            c.likedByMe
                                ? Icons.favorite
                                : Icons.favorite_border,
                            size: 14,
                            color: c.likedByMe
                                ? AppTheme.rougeFonce
                                : AppTheme.texteDiscret,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${c.likes}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: c.likedByMe
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: c.likedByMe
                                  ? AppTheme.rougeFonce
                                  : AppTheme.texteDiscret,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  if (onRepondre != null)
                    InkWell(
                      onTap: onRepondre,
                      borderRadius: BorderRadius.circular(999),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          'Répondre',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.texteDiscret,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
