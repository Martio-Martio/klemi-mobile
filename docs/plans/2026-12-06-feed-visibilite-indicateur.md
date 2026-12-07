# Visibilité du feed et expiration des succès Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Afficher dans « Pour toi » les contenus publics, personnels et partagés aux groupes, tout en masquant automatiquement les générations réussies et en alignant le chip sur la langue de lecture.

**Architecture:** L’API NestJS construit des conditions TypeORM en OU pour les trois sources de visibilité, sans changer les DTO ni la pagination. Le tracker Flutter retire les succès après quatre secondes via un `Timer`, tandis que `AppState` synchronise le chip uniquement lorsque celui-ci affiche déjà une langue de lecture.

**Tech Stack:** Flutter/Dart, NestJS, TypeORM, Jest, flutter_test.

---

### Task 1: Étendre la visibilité API de « Pour toi »

**Files:**
- Modify: `../klemi-api/src/modules/mobile-feed/mobile-feed.service.ts`
- Test: `../klemi-api/src/modules/mobile-feed/mobile-feed.service.spec.ts`

**Step 1: Écrire les tests de visibilité**

Ajouter des tests qui vérifient les conditions `where` transmises à chaque repository :

```ts
expect(quizRepo.find).toHaveBeenCalledWith(
  expect.objectContaining({
    where: expect.arrayContaining([
      expect.objectContaining({
        visibility: QuizVisibility.PUBLIC,
        status: QuizStatus.PUBLISHED,
        language: 'fr',
      }),
      expect.objectContaining({
        userId: 'u',
        status: QuizStatus.PUBLISHED,
        language: 'fr',
      }),
    ]),
  }),
);
```

Ajouter un service avec `groupsService.findMyGroups` qui renvoie `[{ id: 'g1' }]` et `groupContentRepo.find` qui renvoie un lien vers `q-groupe`. Vérifier la condition supplémentaire :

```ts
expect.objectContaining({
  id: expect.anything(),
  status: QuizStatus.PUBLISHED,
  language: 'fr',
})
```

Vérifier aussi : aucune condition de groupe quand l’utilisateur n’a aucun groupe ; aucun accès aux groupes étrangers ; statut et langue présents dans chaque branche ; curseur présent dans chaque branche ; « Abonnements » conserve son filtre actuel. Adapter les anciennes assertions de langue, qui attendent actuellement un objet `where`, pour accepter le tableau de conditions.

**Step 2: Vérifier l’échec attendu**

Run: `npx jest --config jest.config.js src/modules/mobile-feed/mobile-feed.service.spec.ts --runInBand`

Expected: les nouvelles assertions de propriétaire et de groupe échouent car le service ne filtre que sur `PUBLIC`.

**Step 3: Implémenter la visibilité minimale**

Dans `getFeed`, charger les groupes une seule fois pour les onglets autres que `abonnements`, puis les liens `GroupContent` avec `groupId: In(groupIds)`. Construire un `Record<GroupContentType, string[]>`.

Dans chaque méthode `fetch*Page`, conserver le filtre public actuel pour `abonnements`. Pour « Pour toi », produire :

```ts
const where = [
  { ...base, visibility: publicVisibility },
  { ...base, [ownerField]: userId },
  if (groupIds.length > 0) { ...base, id: In(groupIds) },
];
```

`base` contient le statut, la langue et le curseur éventuel. Utiliser `userId` pour les quiz et `utilisateurId` pour les fiches et podcasts. Aucun contenu d’un groupe étranger ne doit être ajouté aux identifiants.

**Step 4: Vérifier le service**

Run: `npx jest --config jest.config.js src/modules/mobile-feed/mobile-feed.service.spec.ts --runInBand`

Expected: tous les tests du service passent.

**Step 5: Commit API**

```bash
git add src/modules/mobile-feed/mobile-feed.service.ts src/modules/mobile-feed/mobile-feed.service.spec.ts
git commit -m "feat: inclure les contenus personnels et de groupe dans le feed"
```

### Task 2: Faire expirer les succès du tracker

**Files:**
- Modify: `lib/Widgets/job_processing_tracker.dart`
- Test: `test/job_processing_tracker_test.dart`

**Step 1: Écrire le test de disparition**

Créer un job dont le statut devient `completed`, afficher le tracker, puis utiliser le temps simulé :

```dart
expect(find.text('Génération terminée'), findsOneWidget);
await tester.pump(const Duration(seconds: 3));
expect(find.byType(Card), findsOneWidget);
await tester.pump(const Duration(seconds: 1));
await tester.pump();
expect(suivi.jobs, isEmpty);
expect(find.byType(Card), findsNothing);
```

Ajouter un test avec un échec terminal : après quatre secondes, `suivi.jobs` et la carte restent présents. Ajouter un test de succès persisté avant `demarrer()` pour vérifier qu’il expire aussi au redémarrage.

**Step 2: Vérifier l’échec attendu**

Run: `flutter test test/job_processing_tracker_test.dart`

Expected: le succès reste présent après quatre secondes.

**Step 3: Ajouter le minuteur minimal**

Dans `_JobProcessingTrackerState`, ajouter `Timer? _expirationSucces`. Dans le builder, programmer un seul timer de quatre secondes s’il existe des jobs terminés. À son déclenchement, appeler `widget.suivi.retirer(job.jobId)` pour chaque job encore terminé. Annuler le timer s’il n’y a plus de succès et dans `dispose()`.

Ne pas retirer les jobs actifs ou échoués. Ne pas modifier la restauration des jobs dans le provider : le widget doit expirer aussi les succès restaurés.

**Step 4: Vérifier le widget**

Run: `flutter test test/job_processing_tracker_test.dart`

Expected: tous les tests passent, y compris l’ouverture manuelle d’un succès avant expiration.

**Step 5: Commit mobile**

```bash
git add lib/Widgets/job_processing_tracker.dart test/job_processing_tracker_test.dart
git commit -m "fix: masquer automatiquement les générations réussies"
```

### Task 3: Aligner le chip sur la langue de lecture du profil

**Files:**
- Modify: `lib/Providers/app_state.dart`
- Test: `test/app_state_test.dart`

**Step 1: Écrire les tests de langue**

Créer un `AppState`, appliquer un profil avec `profil: {'langue': 'en'}`, puis vérifier `etat.langue.id == 'en'` et `etat.langueInterface.id == 'en'`. Ajouter un second test qui choisit d’abord une langue audio locale avec `choisirLangue`, applique ensuite le profil `en`, et vérifie que `langueInterface` conserve la langue locale.

**Step 2: Vérifier l’échec attendu**

Run: `flutter test test/app_state_test.dart`

Expected: le premier test échoue car `langueInterface` reste `fr`.

**Step 3: Implémenter la synchronisation**

Dans `definirDepuisProfil`, lorsque `trouve` est une langue de lecture :

```dart
if (estLangueLecture(trouve)) {
  _langue = trouve;
  if (estLangueLecture(_langueInterface)) _langueInterface = trouve;
}
```

Ne pas modifier la persistance ni les préférences audio.

**Step 4: Vérifier l’état**

Run: `flutter test test/app_state_test.dart test/langue_interface_test.dart`

Expected: tous les tests passent.

**Step 5: Commit mobile**

```bash
git add lib/Providers/app_state.dart test/app_state_test.dart
git commit -m "fix: synchroniser le chip avec la langue de lecture du profil"
```

### Task 4: Vérification complète et scénario réel

**Files:**
- Modify si nécessaire: documentation concernée par le comportement final.

**Step 1: Vérifier le mobile**

Run: `flutter analyze && flutter test`

Expected: aucun problème d’analyse et tous les tests passent.

**Step 2: Vérifier l’API**

Run: `npm run test && npm run build` depuis `../klemi-api`.

Expected: toutes les suites passent et le build NestJS se termine sans erreur.

**Step 3: Vérifier le scénario réel**

Laisser le serveur `start --watch` du répertoire principal actif sur le port `7500`. Lancer :

```bash
flutter run -d 8811EC45-463B-4583-B16F-2142819BE4FF --dart-define=API_BASE_URL=http://localhost:7500/api
```

Ouvrir « Pour toi » avec une session disposant d’un contenu personnel publié/actif/terminé dans la langue choisie. Vérifier que ce contenu apparaît sans mock, qu’un contenu privé d’un tiers n’apparaît pas, et que la carte « Génération terminée » disparaît après quatre secondes.

**Step 4: Contrôle final**

Run: `git status --short --branch` dans les deux dépôts.

Expected: aucun fichier temporaire ou artefact généré suivi ; seuls les commits volontaires et les modifications explicitement demandées restent.
