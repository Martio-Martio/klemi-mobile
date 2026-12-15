import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Configuration/langues.dart';
import '../../Configuration/matieres.dart';
import '../../Models/feed_item.dart';
import '../../Providers/app_state.dart';
import '../../Services/api_exception.dart';
import '../../Services/creation_api.dart';
import '../../Services/mobile_titles_api.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/klemi_zone_photos.dart';
import '../Auth/langue_page.dart';

typedef SelecteurFichier =
    Future<File?> Function(List<String> extensionsAutorisees);

/// 3.1 · Créer un contenu : type, source, langue effective, options, génération.
class CreerPage extends StatefulWidget {
  final VoidCallback? onGenere;
  final void Function(JobCreation job)? onJobCree;
  final CreationApi? api; // injectable pour tests
  final SelecteurFichier? selecteurFichier;
  final ImagePicker? imagePicker;
  const CreerPage({
    super.key,
    this.onGenere,
    this.onJobCree,
    this.api,
    this.selecteurFichier,
    this.imagePicker,
  });

  @override
  State<CreerPage> createState() => _CreerPageState();
}

class _CreerPageState extends State<CreerPage> {
  TypeContenu _type = TypeContenu.quiz;
  String _source = 'file';
  int _questions = 10;
  int _duree = 0; // 0 court, 1 moyen
  File? _fichier;
  int? _tailleFichier;
  List<File> _photos = const [];
  bool _enCours = false;

  final _texte = TextEditingController();
  final _urlYoutube = TextEditingController();
  final _titreController = TextEditingController();
  bool _genererTitreAuto = true;
  bool _previewTitreEnCours = false;

  late final CreationApi _api = widget.api ?? CreationApi();
  late final MobileTitlesApi _titresApi = MobileTitlesApi();

  List<String> get _extensionsFichier => _type == TypeContenu.podcast
      ? const ['pdf']
      : const ['pdf', 'docx', 'pptx'];

  @override
  void dispose() {
    _texte.dispose();
    _urlYoutube.dispose();
    _titreController.dispose();
    super.dispose();
  }

  bool get _sourceSynchrone => _source == 'text';

  bool get _peutDemanderSuggestion {
    if (_source != 'text') return false;
    return _texte.text.trim().length >= 40;
  }

  Color get _couleurType => switch (_type) {
    TypeContenu.quiz => AppTheme.orange,
    TypeContenu.fiche => AppTheme.vert,
    TypeContenu.podcast => AppTheme.bleu,
  };

  String get _libelleCta => switch (_type) {
    TypeContenu.quiz => 'Générer le quiz',
    TypeContenu.fiche => 'Générer la fiche',
    TypeContenu.podcast => 'Générer le podcast',
  };

  /// Langue effective = `langue` pour quiz/fiche, `langueAudio` pour podcast.
  /// Règle split Phase 2 — l'API renverra 400 `UNSUPPORTED_LANGUAGE` si la
  /// langue n'est pas cohérente avec le type.
  Langue _langueEffective(AppState etat) => switch (_type) {
    TypeContenu.quiz || TypeContenu.fiche => etat.langue,
    TypeContenu.podcast => etat.langueAudio,
  };

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final langue = _langueEffective(etat);
    final quota = etat.quotaPour(_type);
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Créer', style: Theme.of(context).textTheme.titleLarge),
                if (quota != null) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.blanc,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppTheme.bordure),
                      ),
                      child: Text(
                        '${quota.restantes} ${switch (_type) {
                          TypeContenu.quiz => 'quiz restants',
                          TypeContenu.fiche => 'fiches restantes',
                          TypeContenu.podcast => 'podcasts restants',
                        }}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.texteDiscret,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            _bandeauLangue(langue),
            const SizedBox(height: 14),
            _titre('Que veux‑tu créer ?'),
            Row(
              children: [
                _carteType(
                  TypeContenu.quiz,
                  'Quiz',
                  Icons.help_outline,
                  AppTheme.orange,
                ),
                const SizedBox(width: 8),
                _carteType(
                  TypeContenu.fiche,
                  'Fiche',
                  Icons.description_outlined,
                  AppTheme.vert,
                ),
                const SizedBox(width: 8),
                _carteType(
                  TypeContenu.podcast,
                  'Podcast',
                  Icons.mic_none,
                  AppTheme.bleu,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _titre('À partir de'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3,
              children: [
                _carteSource(
                  'file',
                  'Fichier',
                  _type == TypeContenu.podcast
                      ? 'PDF uniquement'
                      : 'PDF, DOCX, PPTX',
                  Icons.insert_drive_file_outlined,
                ),
                _carteSource(
                  'photo',
                  'Photo du cours',
                  _type == TypeContenu.podcast
                      ? 'Quiz/fiche uniquement'
                      : 'Appareil photo',
                  Icons.photo_camera_outlined,
                  disponible: _type != TypeContenu.podcast,
                ),
                _carteSource('text', 'Texte', 'Coller ou dicter', Icons.notes),
              ],
            ),
            const SizedBox(height: 12),
            _zoneSource(),
            const SizedBox(height: 16),
            _sectionTitre(langue),
            const SizedBox(height: 16),
            switch (_type) {
              TypeContenu.quiz => _optionsQuiz(etat),
              TypeContenu.podcast => _optionsPodcast(),
              TypeContenu.fiche => _optionsFiche(),
            },
            const SizedBox(height: 24),
            KlemiBouton(
              libelle: _libelleCta,
              icone: Icons.auto_awesome,
              iconeADroite: false,
              couleur: _couleurType,
              onPressed: _enCours ? null : () => _soumettre(etat),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Bandeau langue ────────────────────────────────────────────────────

  Widget _bandeauLangue(Langue langue) {
    final usePolicesSecours =
        langue.id == 'bm' || langue.id == 'sus' || langue.id == 'ful';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppTheme.bleuClair,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.bleu.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppTheme.bleuFonce),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 13, color: AppTheme.navy),
                    children: [
                      TextSpan(text: 'Ce $_motType sera généré en '),
                      TextSpan(
                        text: langue.nom,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontFamilyFallback: AppTheme.famillesSecours,
                        ),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
                if (usePolicesSecours)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Le contenu utilisera les lettres ɛ ɔ ɓ ɗ ŋ.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.texteSecondaire,
                        fontFamilyFallback: AppTheme.famillesSecours,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(context).push(routeGlissante(const LanguePage())),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            child: const Text(
              'Changer',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppTheme.bleuFonce,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String get _motType => switch (_type) {
    TypeContenu.quiz => 'quiz',
    TypeContenu.fiche => 'fiche',
    TypeContenu.podcast => 'podcast',
  };

  // ─── Zone source ───────────────────────────────────────────────────────

  Widget _zoneSource() {
    return switch (_source) {
      'photo' => KlemiZonePhotos(
        photos: _photos,
        picker: widget.imagePicker,
        onChanged: (liste) => setState(() => _photos = liste),
      ),
      'youtube' => TextField(
        controller: _urlYoutube,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(
          fontSize: 16,
          color: AppTheme.navy,
          fontFamilyFallback: AppTheme.famillesSecours,
        ),
        decoration: const InputDecoration(
          labelText: 'Lien de la vidéo YouTube',
          hintText: 'https://www.youtube.com/watch?v=…',
          prefixIcon: Icon(Icons.smart_display_outlined),
        ),
      ),
      'text' => TextField(
        controller: _texte,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        minLines: 6,
        maxLines: 10,
        style: const TextStyle(
          fontSize: 16,
          color: AppTheme.navy,
          fontFamilyFallback: AppTheme.famillesSecours,
        ),
        decoration: const InputDecoration(
          labelText: 'Contenu du cours',
          hintText: 'Colle, saisis ou dicte le texte de ton cours…',
          alignLabelWithHint: true,
        ),
      ),
      _ => _zoneFichier(),
    };
  }

  Widget _zoneFichier() {
    final fichier = _fichier;
    if (fichier == null) {
      return OutlinedButton.icon(
        onPressed: _choisirFichier,
        icon: const Icon(Icons.upload_outlined),
        label: const Text('Choisir un fichier'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          foregroundColor: AppTheme.navy,
          side: const BorderSide(color: AppTheme.bordurePointillee, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      );
    }

    final extension = p
        .extension(fichier.path)
        .replaceFirst('.', '')
        .toUpperCase();
    return InkWell(
      onTap: _choisirFichier,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.beigeClair,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.bordurePointillee, width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.blanc,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.bordure),
              ),
              child: const Icon(
                Icons.description_outlined,
                size: 20,
                color: AppTheme.navy,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.basename(fichier.path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$extension · ${_formaterTaille(_tailleFichier ?? 0)} · prêt',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.texteDiscret,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Retirer le fichier',
              onPressed: () => setState(() {
                _fichier = null;
                _tailleFichier = null;
              }),
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _choisirFichier() async {
    final extensions = _extensionsFichier;
    try {
      File? selection;
      if (widget.selecteurFichier != null) {
        selection = await widget.selecteurFichier!(extensions);
      } else {
        final resultat = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: extensions,
          allowMultiple: false,
        );
        if (resultat == null) return;
        final chemin = resultat.files.single.path;
        if (chemin == null) {
          _snack(
            'Impossible de lire le chemin de ce fichier. Essaie un autre document.',
          );
          return;
        }
        selection = File(chemin);
      }
      if (selection == null || !mounted) return;
      final extension = p
          .extension(selection.path)
          .replaceFirst('.', '')
          .toLowerCase();
      if (!extensions.contains(extension)) {
        _snack(
          'Format non pris en charge. Choisis ${extensions.join(', ').toUpperCase()}.',
        );
        return;
      }
      if (!selection.existsSync()) {
        _snack(
          'Le fichier sélectionné n\'est plus accessible. Choisis-le à nouveau.',
        );
        return;
      }
      final taille = selection.lengthSync();
      setState(() {
        _fichier = selection;
        _tailleFichier = taille;
      });
    } on Exception {
      if (mounted) {
        _snack('Impossible d\'ouvrir le sélecteur de fichiers. Réessaie.');
      }
    }
  }

  String _formaterTaille(int octets) {
    if (octets >= 1024 * 1024) {
      return '${(octets / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} Mo';
    }
    if (octets >= 1024) return '${(octets / 1024).ceil()} Ko';
    return '$octets octets';
  }

  // ─── Options par type ──────────────────────────────────────────────────

  Widget _optionsQuiz(AppState etat) {
    return Row(
      children: [
        Expanded(
          child: CarteBlanche(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Questions',
                  style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _plusMoins(
                      Icons.remove,
                      () => setState(
                        () =>
                            _questions = (_questions - 5).clamp(5, 40).toInt(),
                      ),
                    ),
                    Text(
                      '$_questions',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    _plusMoins(
                      Icons.add,
                      () => setState(
                        () =>
                            _questions = (_questions + 5).clamp(5, 40).toInt(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: CarteBlanche(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Niveau',
                  style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${etat.classe} · ${etat.niveauEtudes.libelle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const Icon(Icons.expand_more, size: 16),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _optionsPodcast() {
    return CarteBlanche(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Durée · deux voix (Fanta et Musa)',
            style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
          ),
          const SizedBox(height: 6),
          KlemiSegments(
            libelles: const ['Court · 5 min', 'Moyen · 12 min'],
            index: _duree,
            onChanged: (i) => setState(() => _duree = i),
          ),
        ],
      ),
    );
  }

  Widget _optionsFiche() {
    return const CarteBlanche(
      padding: EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sections',
            style: TextStyle(fontSize: 11, color: AppTheme.texteDiscret),
          ),
          SizedBox(height: 4),
          Text(
            'Essentiel · Dates clés · Lexique bilingue',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  // ─── Submit ────────────────────────────────────────────────────────────

  Future<void> _soumettre(AppState etat) async {
    if (_enCours || !_formulaireValide()) return;

    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vérifier avant de générer'),
        content: _contenuRecapitulatif(etat),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmer et générer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted || _enCours) return;
    await _generer(etat);
  }

  bool _formulaireValide() {
    // Validation côté UI : les combos impossibles ne doivent pas atteindre
    // l'API (sinon 400 UNSUPPORTED_LANGUAGE ou 400 PODCAST_IMAGES_NON_SUPPORTE).
    if (_type == TypeContenu.podcast && _source == 'photo') {
      _snack(
        'Les podcasts ne se génèrent pas depuis des photos — choisis texte ou fichier.',
      );
      return false;
    }
    if (_source == 'photo' && _photos.isEmpty) {
      _snack('Ajoute au moins une photo de ton cours.');
      return false;
    }
    if (_source == 'file') {
      final fichier = _fichier;
      if (fichier == null) {
        _snack('Choisis un fichier avant de lancer la génération.');
        return false;
      }
      if (!fichier.existsSync()) {
        _snack(
          'Le fichier sélectionné n\'est plus accessible. Choisis-le à nouveau.',
        );
        return false;
      }
      final extension = p
          .extension(fichier.path)
          .replaceFirst('.', '')
          .toLowerCase();
      if (!_extensionsFichier.contains(extension)) {
        _snack(
          'Ce format de fichier n\'est pas pris en charge pour $_motType.',
        );
        return false;
      }
    }
    if (_source == 'text' && _texte.text.trim().isEmpty) {
      _snack('Ajoute un texte avant de lancer la génération.');
      return false;
    }
    if (_source == 'youtube' &&
        !_estUrlYoutubeValide(_urlYoutube.text.trim())) {
      _snack('Colle une URL YouTube valide (youtube.com ou youtu.be).');
      return false;
    }
    if (!_genererTitreAuto && _titreController.text.trim().isEmpty) {
      _snack('Saisis un titre ou passe en mode « Auto ».');
      return false;
    }
    return true;
  }

  Widget _contenuRecapitulatif(AppState etat) {
    final type = switch (_type) {
      TypeContenu.quiz => 'Quiz',
      TypeContenu.fiche => 'Fiche',
      TypeContenu.podcast => 'Podcast',
    };
    final source = switch (_source) {
      'file' => 'Fichier',
      'photo' => 'Photo du cours',
      'text' => 'Texte',
      _ => 'YouTube',
    };
    final options = switch (_type) {
      TypeContenu.quiz =>
        '$_questions questions · ${etat.classe} · ${etat.niveauEtudes.libelle}',
      TypeContenu.fiche => 'Essentiel · Dates clés · Lexique bilingue',
      TypeContenu.podcast => _duree == 0 ? 'Court · 5 min' : 'Moyen · 12 min',
    };
    final titreLigne = _genererTitreAuto
        ? 'Titre : généré automatiquement'
        : 'Titre : ${_titreController.text.trim()}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Type : $type'),
        Text('Source : $source'),
        Text(
          'Langue : ${_langueEffective(etat).nom}',
          style: const TextStyle(fontFamilyFallback: AppTheme.famillesSecours),
        ),
        Text(options),
        Text(
          titreLigne,
          style: const TextStyle(fontFamilyFallback: AppTheme.famillesSecours),
        ),
      ],
    );
  }

  Future<void> _generer(AppState etat) async {
    final langue = _langueEffective(etat).id;
    final titreSaisi = _titreController.text.trim();
    final options = OptionsCreation(
      nombreQuestions: _questions,
      dureePodcast: _duree == 0 ? 'court' : 'moyen',
      titre: _genererTitreAuto || titreSaisi.isEmpty ? null : titreSaisi,
    );

    setState(() => _enCours = true);
    EasyLoading.show(status: '${_libelleCta.toLowerCase()}…');
    try {
      final job = await _lancerGeneration(langue, options);
      if (!mounted) return;
      EasyLoading.dismiss();
      if (job.jobId.trim().isEmpty) {
        throw const ApiException(
          statusCode: 500,
          message: 'Le serveur n’a pas renvoyé d’identifiant de traitement.',
        );
      }
      widget.onJobCree?.call(job);
      _snack(
        'Génération lancée. Suis sa progression dans le suivi des traitements.',
      );
      widget.onGenere?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      EasyLoading.dismiss();
      _surErreurApi(e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<JobCreation> _lancerGeneration(
    String langue,
    OptionsCreation options,
  ) async {
    final source = _construireSource();
    return switch (_type) {
      TypeContenu.quiz => switch (source) {
        SourceFichier() => _api.genererQuizDepuisFichier(
          source,
          language: langue,
          options: options,
        ),
        SourceImages() => _api.genererQuizDepuisImages(
          source,
          language: langue,
          options: options,
        ),
        SourceYoutube() => _api.genererQuizDepuisYoutube(
          source,
          language: langue,
          options: options,
        ),
        SourceTexte() => _api.genererQuizDepuisTexte(
          source,
          language: langue,
          options: options,
        ),
      },
      TypeContenu.fiche => switch (source) {
        SourceFichier() => _api.genererFicheDepuisFichier(
          source,
          language: langue,
          options: options,
        ),
        SourceImages() => _api.genererFicheDepuisImages(
          source,
          language: langue,
          options: options,
        ),
        SourceYoutube() => _api.genererFicheDepuisYoutube(
          source,
          language: langue,
          options: options,
        ),
        SourceTexte() => _api.genererFicheDepuisTexte(
          source,
          language: langue,
          options: options,
        ),
      },
      TypeContenu.podcast => _api.genererPodcast(
        source,
        language: langue,
        options: options,
      ),
    };
  }

  SourceCreation _construireSource() {
    return switch (_source) {
      'photo' => SourceImages(_photos),
      'youtube' => SourceYoutube(_urlYoutube.text.trim()),
      'text' => SourceTexte(_texte.text.trim()),
      _ => SourceFichier(_fichier!),
    };
  }

  bool _estUrlYoutubeValide(String valeur) {
    final uri = Uri.tryParse(valeur);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final hote = uri.host.toLowerCase();
    return hote == 'youtu.be' ||
        hote == 'youtube.com' ||
        hote.endsWith('.youtube.com');
  }

  void _surErreurApi(ApiException e) {
    if (e.code == 'UNSUPPORTED_LANGUAGE') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Cette langue n\'est pas supportée pour ce type de contenu.',
          ),
          action: SnackBarAction(
            label: 'Changer',
            onPressed: () =>
                Navigator.of(context).push(routeGlissante(const LanguePage())),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (e.statusCode == 402 || e.code == 'QUOTA_DEPASSE') {
      _snack('Quota de générations atteint. Pense à passer Premium !');
      return;
    }
    _snack(e.message);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // ─── Petits widgets utilitaires ────────────────────────────────────────

  Widget _sectionTitre(Langue langue) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _titre('Titre'),
        Row(
          children: [
            Expanded(
              child: _boutonModeTitre(
                libelle: 'Auto',
                icone: Icons.auto_awesome_outlined,
                actif: _genererTitreAuto,
                onTap: () => setState(() => _genererTitreAuto = true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _boutonModeTitre(
                libelle: 'Saisir',
                icone: Icons.edit_outlined,
                actif: !_genererTitreAuto,
                onTap: () => setState(() => _genererTitreAuto = false),
              ),
            ),
          ],
        ),
        if (!_genererTitreAuto) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _titreController,
            maxLength: 120,
            decoration: const InputDecoration(
              hintText: 'Ex. Révisions bac — Soundiata Keïta',
              counterText: '',
            ),
          ),
        ] else if (_sourceSynchrone) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Le titre sera généré à partir de ton texte.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.texteDiscret,
                    fontFamilyFallback: AppTheme.famillesSecours,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _peutDemanderSuggestion && !_previewTitreEnCours
                    ? () => _demanderSuggestionTitre(langue)
                    : null,
                icon: _previewTitreEnCours
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high_outlined, size: 18),
                label: const Text('Suggérer'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ] else ...[
          const SizedBox(height: 8),
          const Text(
            'Un titre sera généré après analyse du contenu.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.texteDiscret,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
        ],
      ],
    );
  }

  Widget _boutonModeTitre({
    required String libelle,
    required IconData icone,
    required bool actif,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: actif ? _couleurType.withValues(alpha: 0.12) : AppTheme.blanc,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: actif ? _couleurType : AppTheme.bordure,
            width: actif ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, size: 18, color: AppTheme.navy),
            const SizedBox(width: 6),
            Text(
              libelle,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _demanderSuggestionTitre(Langue langue) async {
    if (_previewTitreEnCours) return;
    setState(() => _previewTitreEnCours = true);
    final suggestion = await _titresApi.suggerer(
      type: _type,
      contenu: _texte.text,
      langue: langue.id,
    );
    if (!mounted) return;
    setState(() {
      _previewTitreEnCours = false;
      if (suggestion != null && suggestion.isNotEmpty) {
        _titreController.text = suggestion;
        _genererTitreAuto = false;
      }
    });
    if (suggestion == null) {
      _snack(
        'Pas de suggestion disponible pour le moment. Tu peux saisir un titre.',
      );
    }
  }

  Widget _titre(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );

  Widget _carteType(
    TypeContenu type,
    String libelle,
    IconData icone,
    Color couleur,
  ) {
    final actif = _type == type;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _type = type),
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 80,
          decoration: BoxDecoration(
            color: AppTheme.blanc,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: actif ? couleur : AppTheme.bordure,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: couleur,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icone, size: 18, color: AppTheme.navy),
              ),
              const SizedBox(height: 6),
              Text(
                libelle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _carteSource(
    String id,
    String libelle,
    String indice,
    IconData icone, {
    bool disponible = true,
  }) {
    final actif = _source == id;
    return Opacity(
      opacity: disponible ? 1 : 0.5,
      child: InkWell(
        onTap: disponible ? () => setState(() => _source = id) : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.blanc,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: actif ? AppTheme.navy : AppTheme.bordure,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Icon(icone, size: 20, color: AppTheme.navy),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      libelle,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      indice,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.texteDiscret,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _plusMoins(IconData icone, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: AppTheme.beigeClair,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.bordure),
        ),
        child: Icon(icone, size: 16, color: AppTheme.navy),
      ),
    );
  }
}
