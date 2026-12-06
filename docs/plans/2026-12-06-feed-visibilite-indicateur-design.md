# Visibilité du feed et disparition de l’indicateur de génération

## Contexte

Le feed « Pour toi » ne liste actuellement que les contenus publics. Les jobs de génération réussis restent quant à eux persistés et affichés jusqu’à leur fermeture manuelle. Le profil peut également modifier la langue de lecture sans mettre à jour le chip de langue affiché.

## Décisions

### Visibilité de « Pour toi »

L’API réunit, sans doublon et avec la pagination existante :

- les contenus publics ;
- les contenus appartenant à l’utilisateur connecté, y compris privés ;
- les contenus partagés aux groupes dont l’utilisateur est membre.

Les contraintes de consommabilité et de langue restent obligatoires :

- quiz : `PUBLISHED`, langue de lecture `fr` ou `en` ;
- fiche : `ACTIVE`, langue de lecture ;
- podcast : `COMPLETED`, langue audio.

Un contenu privé ou rattaché à un groupe étranger reste inaccessible. Les brouillons et générations inachevées ne sont pas inclus. « Abonnements » conserve sa règle actuelle : contenus publics des créateurs suivis.

La visibilité est calculée côté API afin de conserver un tri, une pagination et des contrôles d’accès cohérents. Aucun contenu fictif ou fallback de démonstration n’est ajouté.

### Indicateur de génération

Un job réussi reste visible quatre secondes, puis est retiré du suivi et du stockage local. La carte disparaît lorsqu’elle ne contient plus de job. Les jobs actifs restent visibles et les échecs restent affichés jusqu’à fermeture manuelle. Les succès restaurés au démarrage suivent la même expiration.

### Cohérence de langue

Lorsqu’un profil API modifie la langue de lecture, le chip suit cette nouvelle langue s’il affichait déjà `fr` ou `en`. Si l’utilisateur avait choisi d’afficher une langue audio locale, ce choix est préservé.

## Vérification

- Tests API : contenu public, contenu privé du propriétaire, contenu privé d’un tiers refusé, partage à un groupe autorisé ou refusé, statut et langue obligatoires, absence de doublon et pagination.
- Tests Flutter : disparition automatique des succès, conservation des jobs actifs et des échecs, nettoyage du stockage et comportement au démarrage.
- Test de profil : synchronisation du chip avec la langue de lecture, sauf choix audio local.
- Scénario réel : ouvrir « Pour toi » avec un contenu privé appartenant à l’utilisateur connecté et vérifier la disparition de l’indicateur après un succès.
