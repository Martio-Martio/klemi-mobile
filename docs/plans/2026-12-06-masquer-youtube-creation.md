# Masquage de YouTube dans la création — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Ne plus afficher YouTube comme source dans la page de création des quiz, fiches et podcasts.

**Architecture:** Modifier uniquement la grille de sources de `CreerPage`. Conserver intactes la couche `CreationApi`, la validation YouTube et les méthodes de génération existantes.

**Tech Stack:** Flutter, Dart, tests de widgets Flutter.

---

### Task 1: Masquer la source YouTube dans la page de création

**Files:**
- Modify: `lib/Pages/Creer/creer_page.dart:159-192`
- Test: `test/creer_page_test.dart:304-470`

**Step 1: Écrire le test de régression**

Ajouter dans le groupe de `test/creer_page_test.dart` :

```dart
for (final type in ['Quiz', 'Fiche', 'Podcast']) {
  testWidgets('$type masque la source YouTube', (tester) async {
    await afficher(tester);
    await choisirType(tester, type);

    expect(find.text('YouTube'), findsNothing);
    expect(find.text('Fichier'), findsOneWidget);
    expect(find.text('Texte'), findsOneWidget);
  });
}
```

**Step 2: Vérifier que le test échoue avant la correction**

Run: `flutter test test/creer_page_test.dart --plain-name "Quiz masque la source YouTube"`
Expected: FAIL, `find.text('YouTube')` trouve actuellement la carte YouTube.

**Step 3: Retirer la carte YouTube de la grille**

Dans `lib/Pages/Creer/creer_page.dart`, supprimer uniquement cet élément de `GridView.count.children` :

```dart
_carteSource(
  'youtube',
  'YouTube',
  'Lien vidéo',
  Icons.smart_display_outlined,
),
```

Ne modifier ni `_source`, ni `_urlYoutube`, ni `_zoneSource`, ni `_soumettre`, ni `CreationApi`.

**Step 4: Adapter les tests de widgets obsolètes**

Supprimer de `test/creer_page_test.dart` la boucle `casYoutube` et le test `URL non YouTube ne lance aucune génération`, qui tentent de sélectionner une option désormais invisible. Conserver les tests YouTube de `test/creation_api_test.dart`.

**Step 5: Vérifier les tests ciblés**

Run: `flutter test test/creer_page_test.dart test/creation_api_test.dart`
Expected: tous les tests passent, notamment les trois tests d’absence de YouTube et les tests API YouTube conservés.

**Step 6: Vérifier toute l’application**

Run: `flutter test && flutter analyze`
Expected: `All tests passed!` puis `No issues found!`.

**Step 7: Contrôler le résultat**

Run: `git diff --check && git diff --cached --check && git status --short`
Expected: aucune erreur d’espacement ; seuls les fichiers prévus et les changements déjà présents apparaissent.
