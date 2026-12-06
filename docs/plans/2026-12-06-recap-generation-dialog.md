# Récapitulatif avant génération — plan d’implémentation

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Exiger une confirmation dans un `AlertDialog` récapitulatif avant chaque génération de quiz, fiche ou podcast.

**Architecture:** Conserver toute la logique dans `CreerPage`. Séparer la validation du formulaire, l’affichage du récapitulatif et l’envoi API afin que seul un formulaire valide ouvre le dialogue et que seule la confirmation appelle la génération.

**Tech Stack:** Flutter, `material_ui`, Provider, Flutter Test.

---

### Tâche 1 : reproduire l’absence de confirmation

**Fichiers :**
- Modifier : `test/creer_page_test.dart`

**Étape 1 — écrire le test qui échoue**

Ajouter un test qui renseigne un texte valide, tape une fois sur `Générer le quiz`, puis exige le dialogue et l’absence d’appel API :

```dart
testWidgets('Un formulaire valide demande confirmation avant la génération', (tester) async {
  await afficher(tester);
  await choisirSource(tester, 'Texte');
  await tester.enterText(find.byType(TextField), 'Histoire du Mali');

  await soumettreSansReponse(tester, 'Générer le quiz');

  expect(find.text('Vérifier avant de générer'), findsOneWidget);
  expect(find.text('Type : Quiz'), findsOneWidget);
  expect(find.text('Source : Texte'), findsOneWidget);
  expect(find.text('Langue : Français'), findsOneWidget);
  expect(find.textContaining('10 questions'), findsOneWidget);
  expect(requetes, isEmpty);
});
```

**Étape 2 — vérifier l’échec**

Exécuter : `flutter test test/creer_page_test.dart --plain-name "Un formulaire valide demande confirmation avant la génération"`.

Résultat attendu : échec parce que le dialogue est absent et que l’appel API part immédiatement.

### Tâche 2 : afficher le récapitulatif et gérer l’annulation

**Fichiers :**
- Modifier : `lib/Pages/Creer/creer_page.dart`
- Modifier : `test/creer_page_test.dart`

**Étape 1 — ajouter le test d’annulation**

Après l’ouverture du dialogue, taper sur `Annuler`, puis vérifier que le dialogue disparaît et que `requetes` reste vide. Vérifier aussi qu’une nouvelle ouverture reste possible après l’annulation.

**Étape 2 — vérifier l’échec**

Exécuter le test d’annulation et constater que `Annuler` est introuvable avant l’implémentation.

**Étape 3 — implémenter la séparation minimale**

Dans `_soumettre`, conserver le garde `_enCours`, extraire les validations actuelles dans une méthode privée qui retourne un booléen, puis :

```dart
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
```

Déplacer sans modification la construction de `OptionsCreation`, le verrou `_enCours`, `EasyLoading`, l’appel `_lancerGeneration`, les notifications et la gestion d’erreurs dans `_generer`.

Le récapitulatif utilise les valeurs courantes :
- `_motType` avec majuscule pour le type ;
- libellé de source correspondant à `_source` ;
- `_langueEffective(etat).nom` ;
- quiz : `$_questions questions · ${etat.classe} · ${etat.niveauEtudes.libelle}` ;
- fiche : `Essentiel · Dates clés · Lexique bilingue` ;
- podcast : `Court · 5 min` ou `Moyen · 12 min`.

Le `Column` du contenu utilise `mainAxisSize: MainAxisSize.min` pour ne pas occuper tout l’écran.

**Étape 4 — vérifier les tests ciblés**

Exécuter les deux tests précédents. Résultat attendu : succès, aucun appel avant confirmation ou après annulation.

### Tâche 3 : faire confirmer les scénarios existants

**Fichiers :**
- Modifier : `test/creer_page_test.dart`

**Étape 1 — adapter le helper de soumission valide**

Dans `soumettre`, après le tap sur le CTA et `pump`, vérifier le dialogue puis taper sur `Confirmer et générer` avant d’attendre `genere.future` :

```dart
await tester.tap(find.text(libelle));
await tester.pump();
expect(find.text('Vérifier avant de générer'), findsOneWidget);
await tester.tap(find.text('Confirmer et générer'));
await tester.pump();
await genere.future.timeout(const Duration(seconds: 2));
```

Conserver `soumettreSansReponse` sans confirmation afin que les tests de formulaires invalides prouvent aussi que le dialogue ne s’ouvre pas. Ajouter dans ces tests `expect(find.text('Vérifier avant de générer'), findsNothing)`.

**Étape 2 — exécuter tous les tests de création**

Exécuter : `flutter test test/creer_page_test.dart`.

Résultat attendu : tous les cas quiz/fiche/podcast, fichier/texte/photos passent avec exactement un appel après confirmation.

### Tâche 4 : vérification globale

**Fichiers :**
- Vérifier : `lib/Pages/Creer/creer_page.dart`
- Vérifier : `test/creer_page_test.dart`

Exécuter successivement :

```bash
flutter analyze
flutter test
flutter build ios --simulator --dart-define=API_BASE_URL=http://localhost:7500/api
```

Résultats attendus : analyse sans anomalie, suite entièrement verte et compilation iOS réussie. Sur simulateur, vérifier l’ouverture du récapitulatif, l’annulation sans suivi créé, puis la confirmation avec apparition du suivi de génération.

Aucun commit ou push ne sera effectué sans demande explicite de l’utilisateur.
