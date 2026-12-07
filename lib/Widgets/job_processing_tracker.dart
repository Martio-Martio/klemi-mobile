import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../Configuration/app_theme.dart';
import '../Providers/job_tracker_provider.dart';
import '../Services/creation_api.dart';

class JobProcessingTracker extends StatefulWidget {
  final SuiviJobsProvider suivi;
  final Future<void> Function(JobSuivi job)? onOuvrir;

  const JobProcessingTracker({super.key, required this.suivi, this.onOuvrir});

  @override
  State<JobProcessingTracker> createState() => _JobProcessingTrackerState();
}

class _JobProcessingTrackerState extends State<JobProcessingTracker> {
  static const _delaiAffichageSucces = Duration(seconds: 4);

  bool _developpe = false;
  Timer? _expirationSucces;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.suivi,
      builder: (context, _) {
        final jobs = widget.suivi.jobs;
        _gererExpirationSucces(jobs);
        if (jobs.isEmpty) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            margin: EdgeInsets.zero,
            elevation: 8,
            color: AppTheme.blanc,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusCarte),
              side: const BorderSide(color: AppTheme.bordure),
            ),
            clipBehavior: Clip.antiAlias,
            child: _developpe ? _vueDeveloppee(jobs) : _vueReduite(jobs),
          ),
        );
      },
    );
  }

  void _gererExpirationSucces(List<JobSuivi> jobs) {
    if (jobs.every((job) => !job.termine)) {
      _expirationSucces?.cancel();
      _expirationSucces = null;
      return;
    }
    _expirationSucces ??= Timer(_delaiAffichageSucces, () {
      _expirationSucces = null;
      if (!mounted) return;
      final succes = widget.suivi.jobs
          .where((job) => job.termine)
          .map((job) => job.jobId)
          .toList();
      for (final jobId in succes) {
        unawaited(widget.suivi.retirer(jobId));
      }
    });
  }

  Widget _vueReduite(List<JobSuivi> jobs) {
    final actifs = jobs.where((job) => job.actif).toList();
    final progression = actifs.isEmpty
        ? null
        : actifs.fold<int>(0, (total, job) => total + job.pourcentage) /
              actifs.length /
              100;
    return InkWell(
      key: const Key('tracker-toggle'),
      onTap: () => setState(() => _developpe = true),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  actifs.isEmpty
                      ? Icons.check_circle_outline
                      : Icons.auto_awesome,
                  color: actifs.isEmpty
                      ? AppTheme.vertFonce
                      : AppTheme.bleuFonce,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    actifs.isNotEmpty
                        ? '${actifs.length} génération${actifs.length > 1 ? 's' : ''} en cours'
                        : jobs.every((job) => job.termine)
                        ? 'Génération terminée'
                        : 'Traitement à vérifier',
                    style: const TextStyle(
                      color: AppTheme.navy,
                      fontWeight: FontWeight.w700,
                      fontFamilyFallback: AppTheme.famillesSecours,
                    ),
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_up,
                  color: AppTheme.texteDiscret,
                ),
              ],
            ),
            if (actifs.isNotEmpty) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: progression == 0 ? null : progression,
                minHeight: 5,
                color: AppTheme.bleu,
                backgroundColor: AppTheme.bleuClair,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vueDeveloppee(List<JobSuivi> jobs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const Key('tracker-toggle'),
          onTap: () => setState(() => _developpe = false),
          child: const Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 10, 10),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: AppTheme.bleuFonce),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Suivi des générations',
                    style: TextStyle(
                      color: AppTheme.navy,
                      fontWeight: FontWeight.w800,
                      fontFamilyFallback: AppTheme.famillesSecours,
                    ),
                  ),
                ),
                Icon(Icons.keyboard_arrow_down, color: AppTheme.texteDiscret),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppTheme.bordure),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView.separated(
            padding: const EdgeInsets.all(10),
            shrinkWrap: true,
            itemCount: jobs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) => _ligneJob(jobs[index]),
          ),
        ),
      ],
    );
  }

  Widget _ligneJob(JobSuivi job) {
    final couleur = job.echoue
        ? AppTheme.rougeFonce
        : job.termine
        ? AppTheme.vertFonce
        : AppTheme.bleuFonce;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.beigeClair,
        borderRadius: BorderRadius.circular(AppTheme.radiusChamp),
        border: Border.all(color: AppTheme.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_iconeType(job.reference.type), size: 20, color: couleur),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.reference.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.navy,
                        fontWeight: FontWeight.w700,
                        fontFamilyFallback: AppTheme.famillesSecours,
                      ),
                    ),
                    Text(
                      _libelleType(job.reference.type),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.texteDiscret,
                      ),
                    ),
                  ],
                ),
              ),
              if (!job.actif)
                IconButton(
                  key: Key('fermer-${job.jobId}'),
                  onPressed: () => unawaited(widget.suivi.retirer(job.jobId)),
                  tooltip: 'Masquer',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close,
                    size: 18,
                    color: AppTheme.texteDiscret,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            job.echoue
                ? (job.erreur ?? 'La génération a échoué.')
                : job.termine
                ? 'Génération terminée'
                : (job.message?.isNotEmpty ?? false)
                ? job.message!
                : switch (job.etat) {
                    'pending' => 'En attente de traitement…',
                    'active' || 'processing' => 'Génération en cours…',
                    _ => 'Connexion au traitement…',
                  },
            style: TextStyle(
              fontSize: 12,
              color: job.echoue
                  ? AppTheme.rougeFonce
                  : AppTheme.texteSecondaire,
              fontFamilyFallback: AppTheme.famillesSecours,
            ),
          ),
          if (!job.echoue) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: job.termine
                        ? 1
                        : job.pourcentage > 0
                        ? job.pourcentage / 100
                        : null,
                    minHeight: 5,
                    color: couleur,
                    backgroundColor: job.termine
                        ? AppTheme.vertClair
                        : AppTheme.bleuClair,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${job.pourcentage} %',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.texteDiscret,
                  ),
                ),
              ],
            ),
          ],
          if (job.termine &&
              (job.contenuId != null || job.item != null) &&
              widget.onOuvrir != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => unawaited(widget.onOuvrir!(job)),
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Ouvrir'),
              ),
            ),
        ],
      ),
    );
  }

  IconData _iconeType(TypeCreation type) => switch (type) {
    TypeCreation.quiz => Icons.quiz_outlined,
    TypeCreation.fiche => Icons.description_outlined,
    TypeCreation.podcast => Icons.podcasts,
  };

  String _libelleType(TypeCreation type) => switch (type) {
    TypeCreation.quiz => 'Quiz',
    TypeCreation.fiche => 'Fiche de révision',
    TypeCreation.podcast => 'Podcast',
  };

  @override
  void dispose() {
    _expirationSucces?.cancel();
    super.dispose();
  }
}
