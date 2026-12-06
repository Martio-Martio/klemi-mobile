import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../Configuration/app_theme.dart';
import '../../Providers/app_state.dart';
import '../../Widgets/klemi_widgets.dart';

/// 2.2 · Résultat de la série + progression (points, streak, niveau).
class ResultatPage extends StatelessWidget {
  final int? bonnesReponses;
  final int? questions;
  final int? pointsGagnes;

  const ResultatPage({
    super.key,
    this.bonnesReponses,
    this.questions,
    this.pointsGagnes,
  });

  @override
  Widget build(BuildContext context) {
    final etat = context.watch<AppState>();
    final bonnes = bonnesReponses ?? etat.bonnesReponsesSerie;
    final total = questions ?? etat.questionsSerie;
    final pointsSerie = pointsGagnes ?? 0;
    final score = total > 0 ? bonnes / total : 0.0;
    final progression = etat.pointsNiveauSuivant > 0
        ? etat.points / etat.pointsNiveauSuivant
        : 0.0;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BoutonRetour(),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Série terminée · $total questions',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.texteSecondaire,
                      ),
                    ),
                  ),
                  const SizedBox(width: 52),
                ],
              ),
              const SizedBox(height: 18),
              Center(
                child: SizedBox(
                  width: 190,
                  height: 190,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(190, 190),
                        painter: _AnneauScore(score, AppTheme.orange),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RichText(
                            text: TextSpan(
                              style: const TextStyle(
                                  fontFamily: 'Lato', fontWeight: FontWeight.w800, color: AppTheme.navy),
                              children: [
                                TextSpan(
                                    text: '$bonnes',
                                    style: const TextStyle(fontSize: 54, letterSpacing: -2)),
                                TextSpan(
                                    text: '/$total',
                                    style: const TextStyle(fontSize: 26, color: AppTheme.texteDiscret)),
                              ],
                            ),
                          ),
                          Text('+$pointsSerie pts',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.orangeFonce)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text('Série terminée !',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text('$bonnes bonnes réponses sur $total.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: AppTheme.texteSecondaire)),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(child: _Stat('${etat.serieJours}', 'jours de suite')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat(_milliers(etat.points), 'points totaux')),
                  const SizedBox(width: 10),
                  Expanded(child: _Stat('${(score * 100).round()} %', 'de réussite')),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 4,
                children: [
                  Text('Niveau ${etat.niveau} · ${etat.nomNiveau}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  Text('${_milliers(etat.points)} / ${_milliers(etat.pointsNiveauSuivant)}',
                      style: const TextStyle(fontSize: 13, color: AppTheme.texteSecondaire)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progression.clamp(0.0, 1.0).toDouble(),
                  minHeight: 10,
                  backgroundColor: AppTheme.bordure,
                  color: AppTheme.orange,
                ),
              ),
              const SizedBox(height: 18),
              CarteBlanche(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      total - bonnes == 0
                          ? 'Aucune question à revoir'
                          : '${total - bonnes} questions à revoir',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      total - bonnes == 0
                          ? 'Tu as répondu correctement à toutes les questions de cette session.'
                          : 'Rejoue le quiz pour retravailler les notions que tu as manquées.',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppTheme.texteSecondaire,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              KlemiBouton(
                libelle: 'Continuer le feed',
                icone: Icons.keyboard_arrow_up,
                couleur: AppTheme.orange,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(height: 10),
              KlemiBoutonSecondaire(
                libelle: 'Partager mon score sur WhatsApp',
                icone: Icons.ios_share,
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Le partage natif arrive bientôt.'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _milliers(int n) {
    final s = n.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(' ');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }
}

class _Stat extends StatelessWidget {
  final String valeur;
  final String libelle;
  const _Stat(this.valeur, this.libelle);

  @override
  Widget build(BuildContext context) {
    return CarteBlanche(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(valeur, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(libelle, style: const TextStyle(fontSize: 12, color: AppTheme.texteSecondaire)),
        ],
      ),
    );
  }
}

class _AnneauScore extends CustomPainter {
  final double fraction;
  final Color couleur;
  _AnneauScore(this.fraction, this.couleur);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    const epaisseur = 14.0;
    final rayon = size.width / 2 - epaisseur / 2;
    final fond = Paint()
      ..color = AppTheme.bordure
      ..style = PaintingStyle.stroke
      ..strokeWidth = epaisseur;
    final avant = Paint()
      ..color = couleur
      ..style = PaintingStyle.stroke
      ..strokeWidth = epaisseur
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(centre, rayon, fond);
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: rayon),
      -math.pi / 2,
      2 * math.pi * fraction,
      false,
      avant,
    );
  }

  @override
  bool shouldRepaint(_AnneauScore old) => old.fraction != fraction || old.couleur != couleur;
}
