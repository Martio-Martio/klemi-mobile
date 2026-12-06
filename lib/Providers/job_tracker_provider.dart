import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Models/feed_item.dart';
import '../Services/api_exception.dart';
import '../Services/creation_api.dart';

typedef RecupererStatutJob = Future<StatutJob> Function(ReferenceJob job);

class JobSuivi {
  final ReferenceJob reference;
  final String etat;
  final int pourcentage;
  final String? message;
  final String? erreur;
  final String? contenuId;
  final FeedItem? item;
  final DateTime creeLe;
  final DateTime changeLe;
  final DateTime? termineLe;
  final bool completionTraitee;

  const JobSuivi({
    required this.reference,
    required this.etat,
    required this.pourcentage,
    this.message,
    this.erreur,
    this.contenuId,
    this.item,
    required this.creeLe,
    required this.changeLe,
    this.termineLe,
    this.completionTraitee = false,
  });

  String get jobId => reference.jobId;
  bool get termine => etat == 'completed';
  bool get echoue => etat == 'failed';
  bool get actif => !termine && !echoue;

  Map<String, dynamic> versJson() => {
    'jobId': reference.jobId,
    'type': reference.type.name,
    'sourceType': reference.sourceType.name,
    'titre': reference.titre,
    'etat': etat,
    'pourcentage': pourcentage,
    'message': message,
    'erreur': erreur,
    'contenuId': contenuId,
    'creeLe': creeLe.millisecondsSinceEpoch,
    'changeLe': changeLe.millisecondsSinceEpoch,
    'termineLe': termineLe?.millisecondsSinceEpoch,
    'completionTraitee': completionTraitee,
  };

  factory JobSuivi.depuisJson(Map<String, dynamic> json) {
    final jobId = json['jobId'];
    final type = TypeCreation.values.asNameMap()[json['type']];
    final sourceType = TypeSourceCreation.values
        .asNameMap()[json['sourceType']];
    final titre = json['titre'];
    final etat = json['etat'];
    final creeLe = json['creeLe'];
    final changeLe = json['changeLe'];
    if (jobId is! String ||
        jobId.isEmpty ||
        type == null ||
        sourceType == null ||
        titre is! String ||
        etat is! String ||
        creeLe is! num ||
        changeLe is! num) {
      throw const FormatException('Job persisté invalide.');
    }
    final termineLe = json['termineLe'];
    return JobSuivi(
      reference: ReferenceJob(
        jobId: jobId,
        type: type,
        sourceType: sourceType,
        titre: titre,
      ),
      etat: etat,
      pourcentage: ((json['pourcentage'] as num?)?.toInt() ?? 0).clamp(0, 100),
      message: json['message'] as String?,
      erreur: json['erreur'] as String?,
      contenuId: json['contenuId'] as String?,
      creeLe: DateTime.fromMillisecondsSinceEpoch(creeLe.toInt(), isUtc: true),
      changeLe: DateTime.fromMillisecondsSinceEpoch(
        changeLe.toInt(),
        isUtc: true,
      ),
      termineLe: termineLe is num
          ? DateTime.fromMillisecondsSinceEpoch(termineLe.toInt(), isUtc: true)
          : null,
      completionTraitee: json['completionTraitee'] as bool? ?? false,
    );
  }
}

class SuiviJobsProvider extends ChangeNotifier {
  static const cleStockage = 'suivi_jobs_creation_v1';
  static const delaiStagnation = Duration(minutes: 3);
  static const delaiExpiration = Duration(minutes: 25);

  final RecupererStatutJob? _recupererStatut;
  final DateTime Function() _maintenant;
  final Duration intervalle;
  void Function(JobSuivi job)? onComplete;
  CreationApi? _api;

  final List<JobSuivi> _jobs = [];
  Timer? _minuteur;
  bool _cycleEnCours = false;
  bool _detruit = false;

  SuiviJobsProvider({
    CreationApi? api,
    RecupererStatutJob? recupererStatut,
    DateTime Function()? maintenant,
    this.intervalle = const Duration(seconds: 3),
    this.onComplete,
  }) : _api = api,
       _recupererStatut = recupererStatut,
       _maintenant = maintenant ?? DateTime.now;

  List<JobSuivi> get jobs => List.unmodifiable(_jobs);
  int get nombreActifs => _jobs.where((job) => job.actif).length;

  Future<void> demarrer() async {
    final prefs = await SharedPreferences.getInstance();
    if (_detruit) return;
    _jobs.clear();
    final brut = prefs.getString(cleStockage);
    if (brut != null && brut.isNotEmpty) {
      try {
        final liste = jsonDecode(brut);
        if (liste is List) {
          for (final entree in liste) {
            if (entree is! Map<String, dynamic>) continue;
            try {
              final job = JobSuivi.depuisJson(entree);
              if (_jobs.every((j) => j.jobId != job.jobId)) _jobs.add(job);
            } catch (_) {
              // Une entrée corrompue ne doit pas empêcher les autres de reprendre.
            }
          }
        }
      } catch (_) {
        // Le stockage local est un filet de reprise, jamais une source bloquante.
      }
    }
    notifyListeners();
    for (var i = 0; i < _jobs.length; i++) {
      if (_jobs[i].termine && !_jobs[i].completionTraitee) {
        _signalerCompletion(i);
      }
    }
    await _sauver();
    _programmerMinuteur();
    await actualiser();
  }

  Future<void> ajouter(JobCreation creation) async {
    if (creation.jobId.trim().isEmpty) {
      throw ArgumentError.value(
        creation.jobId,
        'jobId',
        'Identifiant de job absent',
      );
    }
    if (_jobs.any((job) => job.jobId == creation.jobId)) return;
    final maintenant = _maintenant();
    _jobs.add(
      JobSuivi(
        reference: ReferenceJob(
          jobId: creation.jobId,
          type: creation.type,
          sourceType: creation.sourceType,
          titre: creation.titre,
        ),
        etat: 'pending',
        pourcentage: 0,
        item: creation.itemImmediat,
        contenuId: creation.itemImmediat?.id,
        creeLe: maintenant,
        changeLe: maintenant,
      ),
    );
    await _sauver();
    if (_detruit) return;
    notifyListeners();
    _programmerMinuteur();
    await actualiser();
  }

  Future<void> actualiser() async {
    if (_cycleEnCours || _detruit) return;
    _cycleEnCours = true;
    try {
      final maintenant = _maintenant();
      for (var i = 0; i < _jobs.length; i++) {
        final job = _jobs[i];
        if (!job.actif) continue;
        if (!maintenant.isBefore(job.creeLe.add(delaiExpiration))) {
          _jobs[i] = _enErreur(
            job,
            'La génération a expiré après 25 minutes. Tu peux la relancer.',
            maintenant,
          );
        } else if (!maintenant.isBefore(job.changeLe.add(delaiStagnation))) {
          _jobs[i] = _enErreur(
            job,
            'Aucune progression depuis 3 minutes. Vérifie ta connexion puis relance si besoin.',
            maintenant,
          );
        }
      }
      await _sauver();
      if (_detruit) return;
      notifyListeners();

      await Future.wait(_jobs.where((job) => job.actif).map(_actualiserJob));
      if (_detruit) return;
      if (_jobs.every((job) => !job.actif)) {
        _minuteur?.cancel();
        _minuteur = null;
      }
    } finally {
      _cycleEnCours = false;
    }
  }

  Future<void> _actualiserJob(JobSuivi job) async {
    try {
      final statut = await _recuperer(job.reference);
      if (_detruit) return;
      final index = _jobs.indexWhere((j) => j.jobId == job.jobId);
      if (index < 0 || !_jobs[index].actif) return;
      final ancien = _jobs[index];
      final maintenant = _maintenant();
      final termine = statut.termine;
      final echecTerminal =
          statut.echoue &&
          (statut.pourcentage <= 0 || statut.pourcentage >= 100);
      final etat = termine
          ? 'completed'
          : echecTerminal
          ? 'failed'
          : statut.echoue
          ? 'processing'
          : statut.etat.toLowerCase();
      final pourcentage = termine ? 100 : statut.pourcentage.clamp(0, 100);
      final message = statut.message ?? ancien.message;
      final aChange =
          ancien.etat != etat ||
          ancien.pourcentage != pourcentage ||
          ancien.message != message;
      final succes = JobSuivi(
        reference: ancien.reference,
        etat: etat,
        pourcentage: pourcentage,
        message: message,
        erreur: echecTerminal
            ? (statut.erreur ?? statut.message ?? 'La génération a échoué.')
            : null,
        contenuId: statut.contenuId ?? ancien.contenuId,
        item: statut.item ?? ancien.item,
        creeLe: ancien.creeLe,
        changeLe: aChange ? maintenant : ancien.changeLe,
        termineLe: termine || echecTerminal ? maintenant : null,
        completionTraitee: ancien.completionTraitee,
      );
      _jobs[index] = succes;
      await _sauver();
      if (_detruit) return;
      notifyListeners();
      if (termine && !succes.completionTraitee) _signalerCompletion(index);
    } on ApiException catch (e) {
      if (e.statusCode == 0 ||
          e.statusCode == 404 ||
          e.statusCode == 408 ||
          e.statusCode == 429 ||
          e.statusCode >= 500) {
        return;
      }
      await _marquerErreurApi(job.jobId, e.message);
    } catch (_) {
      // Réponse invalide ou indisponibilité inattendue : conserver le dernier état.
    }
  }

  Future<StatutJob> _recuperer(ReferenceJob reference) {
    final recuperer = _recupererStatut;
    if (recuperer != null) return recuperer(reference);
    return (_api ??= CreationApi()).statutJob(reference);
  }

  Future<void> _marquerErreurApi(String jobId, String message) async {
    if (_detruit) return;
    final index = _jobs.indexWhere((job) => job.jobId == jobId && job.actif);
    if (index < 0) return;
    _jobs[index] = _enErreur(_jobs[index], message, _maintenant());
    await _sauver();
    if (!_detruit) notifyListeners();
  }

  JobSuivi _enErreur(JobSuivi job, String message, DateTime maintenant) =>
      JobSuivi(
        reference: job.reference,
        etat: 'failed',
        pourcentage: job.pourcentage,
        message: job.message,
        erreur: message,
        contenuId: job.contenuId,
        item: job.item,
        creeLe: job.creeLe,
        changeLe: job.changeLe,
        termineLe: maintenant,
        completionTraitee: job.completionTraitee,
      );

  void _signalerCompletion(int index) {
    final job = _jobs[index];
    _jobs[index] = JobSuivi(
      reference: job.reference,
      etat: job.etat,
      pourcentage: job.pourcentage,
      message: job.message,
      erreur: job.erreur,
      contenuId: job.contenuId,
      item: job.item,
      creeLe: job.creeLe,
      changeLe: job.changeLe,
      termineLe: job.termineLe,
      completionTraitee: true,
    );
    unawaited(_sauver());
    onComplete?.call(_jobs[index]);
  }

  Future<void> retirer(String jobId) async {
    final index = _jobs.indexWhere((job) => job.jobId == jobId);
    if (index < 0 || _jobs[index].actif) return;
    _jobs.removeAt(index);
    await _sauver();
    if (!_detruit) notifyListeners();
  }

  static Future<void> purgerStockage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(cleStockage);
  }

  void _programmerMinuteur() {
    if (_minuteur != null || _detruit || _jobs.every((job) => !job.actif)) {
      return;
    }
    _minuteur = Timer.periodic(intervalle, (_) => unawaited(actualiser()));
  }

  Future<void> _sauver() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      cleStockage,
      jsonEncode(_jobs.map((job) => job.versJson()).toList()),
    );
  }

  @override
  void dispose() {
    _detruit = true;
    _minuteur?.cancel();
    super.dispose();
  }
}
