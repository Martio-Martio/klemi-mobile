# Masquage de YouTube dans la création

## Objectif

Masquer l’option YouTube dans la page de création pour les quiz, les fiches de révision et les podcasts, sans supprimer la prise en charge YouTube de la couche API.

## Design

Dans `lib/Pages/Creer/creer_page.dart`, retirer uniquement la carte `youtube` de la grille « À partir de ». Les choix visibles seront Fichier, Photo du cours et Texte. La source par défaut reste `file`, donc aucune réinitialisation d’état n’est nécessaire.

Les contrôleurs, validations, méthodes de génération et routes YouTube de `CreationApi` restent inchangés. Les tests unitaires de ces méthodes restent également inchangés.

## Tests

Dans `test/creer_page_test.dart`, retirer les scénarios de widgets qui dépendent de la carte YouTube et ajouter un test vérifiant que le libellé YouTube est absent pour chaque type de contenu. Les scénarios Fichier, Photo et Texte doivent continuer à passer.

Vérifier le résultat avec `flutter test` et `flutter analyze`.
