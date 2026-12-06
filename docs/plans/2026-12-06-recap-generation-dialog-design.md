# Récapitulatif avant génération

## Objectif
Afficher une confirmation explicite avant tout appel de génération depuis `CreerPage`, afin que l’utilisateur vérifie les paramètres choisis sans modifier les endpoints ni le suivi des traitements.

## Approche retenue
Utiliser un `AlertDialog` local à `CreerPage`, cohérent avec les dialogues existants de l’application. Aucun composant public supplémentaire n’est nécessaire.

## Parcours
1. L’utilisateur tape sur le bouton de génération.
2. Les validations actuelles s’exécutent. En cas d’erreur, le message existant s’affiche sans ouvrir le dialogue.
3. Si le formulaire est valide, un dialogue présente :
   - le type : Quiz, Fiche ou Podcast ;
   - la source : Fichier, Photo du cours ou Texte ;
   - la langue effectivement utilisée ;
   - les options propres au type : nombre de questions et niveau pour un quiz, sections pour une fiche, durée pour un podcast.
4. « Annuler », un appui en dehors du dialogue ou un retour arrière ferment le dialogue sans appel API.
5. « Confirmer et générer » ferme le dialogue puis appelle une seule fois la logique de génération existante. Le verrou `_enCours` et le suivi global restent inchangés.

## Tests
- Le premier appui affiche le récapitulatif sans appeler l’API.
- Le récapitulatif reflète le type, la source, la langue et les options choisis.
- L’annulation ne déclenche aucune génération.
- La confirmation déclenche exactement une génération avec les mêmes données qu’auparavant.
- Les formulaires invalides continuent d’afficher leurs erreurs sans ouvrir le dialogue.

## Vérification
Exécuter les tests de `CreerPage`, `flutter analyze`, puis toute la suite Flutter. Vérifier également le parcours sur simulateur avec une génération réelle si le compte dispose encore d’un quota.
