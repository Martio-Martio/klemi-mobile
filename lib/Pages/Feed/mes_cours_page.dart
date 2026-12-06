import 'package:material_ui/material_ui.dart';

import '../../Configuration/app_theme.dart';
import '../../Models/social.dart';
import '../../Repositories/cours_repository.dart';
import '../../Widgets/klemi_widgets.dart';
import '../../Widgets/ligne_contenu.dart';
import '../Social/profil_createur_page.dart';

/// Onglet « Mes cours » du feed : groupes et rattachements persistés.
class MesCoursPage extends StatefulWidget {
  final void Function(ContenuResume)? onOuvrir;
  final CoursRepository? repository;
  const MesCoursPage({super.key, this.onOuvrir, this.repository});

  @override
  State<MesCoursPage> createState() => _MesCoursPageState();
}

class _MesCoursPageState extends State<MesCoursPage> {
  late final CoursRepository _repository =
      widget.repository ?? CoursRepository();
  String? _coursId;

  @override
  void initState() {
    super.initState();
    _repository.charger();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        final cours = _selection();
        return RefreshIndicator(
          onRefresh: _repository.charger,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            children: [
              if (_repository.enChargement && _repository.cours.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_repository.erreur != null && _repository.cours.isEmpty)
                Column(
                  children: [
                    const SizedBox(height: 40),
                    Text(
                      _repository.erreur!.message,
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _repository.charger,
                      child: const Text('Réessayer'),
                    ),
                  ],
                )
              else if (_repository.cours.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    'Aucun cours ne t’est encore rattaché.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.texteSecondaire),
                  ),
                )
              else ...[
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final c in _repository.cours) ...[
                        ChoiceChip(
                          label: Text(c.matiere),
                          selected: c.id == cours?.id,
                          onSelected: (_) => setState(() => _coursId = c.id),
                          selectedColor: AppTheme.navy,
                          backgroundColor: AppTheme.blanc,
                          showCheckmark: false,
                          labelStyle: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: c.id == cours?.id
                                ? AppTheme.blanc
                                : AppTheme.navy,
                          ),
                          side: BorderSide(
                            color: c.id == cours?.id
                                ? AppTheme.navy
                                : AppTheme.bordure,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                if (cours != null) ...[
                  const SizedBox(height: 14),
                  _carteCours(cours),
                  const SizedBox(height: 18),
                  if (cours.chapitres.isEmpty)
                    const Text(
                      'Aucun chapitre n’a encore été attribué à ce cours.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.texteSecondaire),
                    )
                  else
                    for (final chapitre in cours.chapitres) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          chapitre.titre,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      for (final contenu in chapitre.contenus) ...[
                        LigneContenu(
                          contenu: contenu,
                          afficherFait: true,
                          sousTitre: ilYA(contenu.publieLe),
                          onTap: () => widget.onOuvrir?.call(contenu),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 10),
                    ],
                ],
              ],
              if (_repository.erreur != null && _repository.cours.isNotEmpty)
                TextButton(
                  onPressed: _repository.charger,
                  child: const Text('Actualisation impossible · Réessayer'),
                ),
            ],
          ),
        );
      },
    );
  }

  Cours? _selection() {
    if (_repository.cours.isEmpty) return null;
    return _repository.cours.firstWhere(
      (cours) => cours.id == _coursId,
      orElse: () => _repository.cours.first,
    );
  }

  Widget _carteCours(Cours cours) {
    final progression = cours.total == 0 ? 0.0 : cours.faits / cours.total;
    final enseignant = cours.enseignant;
    return CarteBlanche(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(initiales: enseignant.initiales, taille: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cours.classe,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${enseignant.nom} · ${enseignant.pseudo}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: "Profil de l'enseignant",
                onPressed: () => Navigator.of(context).push(
                  routeGlissante(
                    ProfilCreateurPage(
                      createur: enseignant,
                      onOuvrir: widget.onOuvrir,
                    ),
                  ),
                ),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Progression du programme',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Text(
                '${cours.faits} / ${cours.total} contenus',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.texteSecondaire,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progression,
              minHeight: 10,
              backgroundColor: AppTheme.bordure,
              color: AppTheme.vert,
            ),
          ),
        ],
      ),
    );
  }
}
