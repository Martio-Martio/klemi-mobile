# Plan d’implémentation — données réelles et suppression des mocks

> Exécution : utiliser la méthode `executing-plans`, lot par lot, avec revue et tests à chaque étape.

## Suivi de l’exécution

- [x] Lot 1 — Fiabiliser les contrats existants
- [x] Lot 2 — Feed, abonnements et social réels
- [x] Lot 3 — Explorer et Mes cours
- [x] Lot 4 — Profil, bibliothèque, paramètres et forfaits
- [x] Lot 5 — Supprimer les comportements simulés
- [x] Lot 6 — Suppression finale et documentation
- [x] Vérifications globales et scénario réel de bout en bout (automatisées — scénario e2e manuel à faire sur device/simulateur)

## Contexte

L’application possède déjà un socle API (`ApiClient`, services feed/profil/social/billing), mais plusieurs écrans affichent encore des fixtures ou des valeurs fictives : feed de secours, Explorer, Mes cours, Abonnements, profil, bibliothèque, notifications, commentaires, forfaits et résultats. Certains contrats Flutter ne correspondent plus aux contrats NestJS réellement implémentés.

**Objectif :** faire de `klemi-api` l’unique source de vérité, conserver les fonctionnalités avec des données persistées, puis supprimer tous les mocks et comportements de démonstration du code de production.

**Architecture :** migration verticale par fonctionnalité, et non réécriture globale. Chaque lot aligne d’abord le contrat API et ses tests, puis branche le service/repository Flutter, puis l’UI. Les réponses réelles mises en cache restent disponibles hors ligne ; aucune donnée fictive ne doit réapparaître en cas d’erreur.

**Technologies :** Flutter/Dart, Provider, `http`, NestJS, TypeORM/PostgreSQL, tests Flutter et Jest. Ajouter `just_audio`, absent actuellement, uniquement pour la lecture réelle des podcasts.

## Approche

1. Écrire ou corriger les tests de contrat avant chaque adaptation.
2. Conserver les ajouts backend sous `/mobile/*`, sans modifier les contrats web existants.
3. Remplacer les fallbacks fictifs par quatre états explicites : chargement, contenu, vide, erreur avec « Réessayer ».
4. Garder l’optimisme UI seulement avec rollback ou file hors ligne ; ne jamais confirmer localement une réussite serveur fictive.
5. Ne supprimer les fichiers mocks et `USE_MOCK` qu’après le branchement de tous leurs consommateurs.

## Changements clés

### Lot 1 — Fiabiliser les contrats existants

**Backend et mobile concernés :**

- `klemi-api/src/modules/mobile-social/`
- `klemi-api/src/modules/mobile-profile/`
- `klemi-mobile/lib/Services/{social_api,profile_api,mobile_feed_api}.dart`
- `klemi-mobile/lib/Models/{social,feed_item}.dart`
- Tests correspondants `social_api_test.dart`, `profile_api_test.dart`, `mobile_feed_api_test.dart`.

**Travaux :**

- Aligner `SocialApi` sur les réponses réelles : profil créateur plat avec `suivi`, follows utilisant `userId`, contenus créateur utilisant `langue`/`createdAt`, commentaires utilisant `pseudo`/`createdAt` et URLs avec `contentType`.
- Rendre `contentId` et `TypeContenu` obligatoires pour les commentaires ; calculer les dates relatives côté client plutôt que recevoir des chaînes fictives `ilYA`.
- Ajouter au contrat commentaires le total réel et la pagination si l’UI conserve ces informations.
- Corriger les préférences pour envoyer `{ data: patch }`, le forfait pour lire `code`, et les quotas pour représenter séparément quiz/fiche/podcast au lieu d’un total inventé.
- Faire retourner par `GET /mobile/me/library` les entrées sauvegardées **hydratées avec leur `FeedItem`**, ou introduire une agrégation backend équivalente ; éviter les N appels depuis l’UI.
- Ajouter au feed les métadonnées nécessaires à une UI persistante : identifiant de l’auteur, `likedByMe`, `savedByMe`, et parser le `audioUrl` podcast déjà exposé par l’API.
- Vérifier les réponses réelles via Swagger et des appels à l’API locale/dev ; utiliser ces payloads comme exemples dans les tests de parsing.

**Critère :** chaque méthode existante possède un test dont le payload reprend le DTO NestJS réel, et les scénarios d’erreur ne retombent sur aucune fixture de production.

### Lot 2 — Feed, abonnements et social réels

**Backend :**

- Dans `mobile-feed.service.ts`, remplacer le retour vide de `tab=abonnements` par une requête sur les contenus publics des créateurs suivis, avec les mêmes langues, mix et curseur que « Pour toi ».
- Dans `mobile-feed.service.ts`/mapper, enrichir auteur, likes et état sauvegardé sans requêtes N+1.
- Ajouter les endpoints `/mobile/me/notifications`, `/unread-count` et `PATCH /mobile/me/notifications/:id/read` en réutilisant l’entité `Notification` existante ; ajouter DTO Swagger et tests Jest.

**Mobile :**

- Étendre `FeedRepository` pour alimenter `AbonnementsPage` avec `TabFeed.abonnements`, pagination et pull-to-refresh.
- Synchroniser `AppState.suivis` depuis l’API après connexion et au rafraîchissement ; initialiser cet ensemble à vide, sans IDs de démonstration.
- Brancher `AbonnementsPage` sur les vrais créateurs suivis et les vraies nouveautés ; les suggestions viendront du repository Explorer du lot 3.
- Charger `ProfilCreateurPage` via `getCreator` et `getCreatorContenus`, avec filtres, pagination, follow/unfollow optimiste et rollback. Supprimer la note « 4,8 » tant qu’aucune donnée de notation n’existe.
- Brancher `CarteFeed` sur `item.auteur.id` plutôt que rechercher un créateur dans `mock_social.dart`.
- Dans `commentaires_sheet.dart` et `notifications_page.dart`, supprimer les replis de démonstration, ajouter pagination, erreur/réessai et rollback en cas d’échec. L’auteur optimiste d’un commentaire doit venir du profil connecté.
- Dans les cartes quiz/fiche/podcast, initialiser like/sauvegarde depuis les champs serveur et gérer l’état réel après rechargement.

**Critère :** suivre un créateur, commenter, liker et marquer une notification lue persistent après fermeture/réouverture de l’application.

### Lot 3 — Explorer et Mes cours

**Explorer :**

- Créer côté API un module additif `mobile-explore` avec DTO, Swagger et tests :
  - `GET /mobile/explore` pour les créateurs suggérés et tendances réelles ;
  - `GET /mobile/explore/contents` avec `q`, `type`, `matiere`, `cursor`, `limit`, `lang`, `langAudio`.
- Définir les tendances à partir de données persistées, par exemple contenus publics récents triés par likes puis date ; recherche sur titre, matière et pseudo du créateur.
- Créer `lib/Services/explorer_api.dart` et `lib/Repositories/explorer_repository.dart` pour gérer chargement, recherche, filtres, curseur et invalidation par langue.
- Refondre `ExplorerPage` pour consommer ce repository, sans `createurs`, `tendances` ni `createurParId`.
- Ouvrir un résultat avec `FeedRepository.assurerContenu(id)` ; supprimer la recherche par titre dans `FeedPage.ouvrir`.

**Mes cours :**

- Réutiliser les `Group` et memberships existants, sans créer une seconde notion de classe.
- Ajouter une projection mobile `GET /mobile/me/courses` retournant cours/groupes, enseignant, chapitres et contenus avec progression réelle.
- Pour couvrir quiz/fiches/podcasts et les chapitres, ajouter si nécessaire une table additive de rattachement `groupId/contentType/contentId/chapterTitle/position`, sa migration et les endpoints d’attribution. Ne pas inventer de chapitres côté client.
- Brancher `MesCoursPage` sur un repository dédié, avec sélection de cours, progression calculée depuis les participations et ouverture par ID. Retirer le CTA « Entrer le code » tant qu’un vrai parcours d’adhésion n’est pas disponible, plutôt que conserver une action fictive.
- Implémenter aussi `tab=mes-cours` de façon cohérente si le repository Feed reste utilisé par cet onglet.

**Critère :** les résultats Explorer, les cours et les contenus affichés correspondent exactement aux enregistrements de la base et aux droits de l’utilisateur connecté.

### Lot 4 — Profil, bibliothèque, paramètres et forfaits

- Dans `AppState`, remplacer les valeurs initiales fictives (`1240` points, série de 5 jours, niveau 4, nom Aminata implicite, suivis, stockage) par des valeurs neutres et un état « profil non chargé ». Ajouter nom, téléphone et initiales issus de `/mobile/me`.
- Faire apparaître les erreurs de `ProfileRepository` dans l’UI avec réessai ; ne plus masquer un échec derrière les anciennes valeurs de démonstration. Vider les données utilisateur et les caches mémoire au logout.
- Refondre `ProfilPage` : nom/classe/établissement/avatar, compteur de notifications, points, série et forfait réels. Charger la bibliothèque via `ProfileApi.chargerBiblio`, avec pagination, filtre hors ligne et ouverture du contenu.
- Remplacer le « 3 certificats » par une statistique issue du `CertificateService` via un contrat mobile, et afficher les vrais certificats séparément des contenus sauvegardés ; ne pas insérer de faux certificat dans la bibliothèque.
- Refondre `ParametresPage` avec nom/téléphone réels et édition `PATCH /mobile/me/profile` pour les champs modifiables. Calculer le stockage depuis les fichiers/cache locaux. Masquer les lignes « 2 appareils » et autres réglages non disponibles au lieu d’afficher des valeurs fixes.
- Dans `ForfaitsPage`, supprimer la constante `forfaits` utilisée comme fallback : liste initialement vide avec chargement, puis résultats API ou erreur/réessai. Déterminer le forfait actuel depuis le code du profil, pas depuis `id == 'FREE'`.
- Vérifier que le paiement réussi recharge le profil et les quotas réels ; aucun changement local de forfait sans confirmation serveur.

**Critère :** les valeurs visibles dans Profil et Paramètres sont identiques à `GET /mobile/me`, la bibliothèque persiste après redémarrage, et une panne de `/mobile/plans` n’affiche aucun tarif codé en dur.

### Lot 5 — Supprimer les comportements simulés

- Dans `CodePage`, supprimer le bypass `tempToken == null → AppShell`. Toute connexion aboutit à une vraie session ; les tests utilisent une API injectée.
- Dans `CarteQuiz`, supprimer le fallback local qui attribue `+20` points et valide une réponse après erreur serveur. Utiliser la réponse API ou `OfflineQueue` avec statut « en attente de synchronisation », puis recharger la progression serveur.
- Dans `ResultatPage`, afficher uniquement les totaux de la session réellement jouée et les données de progression du profil ; retirer tout nom ou percentile fictif restant.
- Ajouter `audioUrl` à `PodcastItem`, à sa sérialisation de cache et à ses tests.
- Ajouter `just_audio` et un lecteur injectable pour `CartePodcast` : play/pause, position et durée réelles, seek ±15 s, vitesse, synchronisation du transcript et libération des ressources. Si `audioUrl` est absent ou illisible, afficher un état indisponible explicite ; ne jamais simuler la progression.
- Les actions encore non implémentées (partage, téléchargement, PDF) peuvent rester explicitement indisponibles ou être masquées, mais ne doivent pas produire de fausses données.

**Critère :** aucun parcours ne permet d’entrer dans l’app sans session valide, de gagner des points fictifs ou de faire avancer un podcast sans flux audio réel.

### Lot 6 — Suppression finale et documentation

- Supprimer `lib/Data/mock_feed.dart` et `lib/Data/mock_social.dart`.
- Supprimer `ApiUrl.useMock`, le paramètre `utiliserMock`, `_pageMock` et toutes les branches de repli fictif.
- Supprimer les constantes/listes de démonstration restantes dans Profil, Forfaits et les pages sociales, ainsi que les commentaires/docstrings décrivant l’ancien comportement.
- Mettre à jour `README.md`, `AGENTS.md`, `CLAUDE.md` et `guide/PLAN_INTEGRATION_API.md` : architecture réelle, cache hors ligne, commandes sans `USE_MOCK`, état des intégrations.
- Conserver les fixtures et `MockClient` uniquement sous `test/` ; ils sont nécessaires pour tester les erreurs et ne constituent pas des données affichées par l’application.

## Vérification

### Automatisée à chaque lot

- Backend : tests Jest ciblés des modules modifiés, puis `npm run test`, `npm run build` et `npm run lint` dans `klemi-api`.
- Mobile : tests ciblés, puis `flutter analyze` et `flutter test` dans `klemi-mobile`.
- Ajouter des tests pour : nouveaux endpoints, filtres d’accès et langues, pagination, parsing des DTO réels, états vide/erreur, rollback, persistance like/save/follow/commentaire, bibliothèque et lecteur podcast.
- Rechercher dans `lib/` toute référence restante à `mock`, `Demo`, `USE_MOCK`, `Aminata`, `Lycée Askia`, aux anciennes listes et aux fallbacks locaux ; le résultat final doit être vide hors termes légitimes sans donnée de démonstration.

### Scénario réel de bout en bout

Sur API locale puis Railway dev lorsqu’elle est déployée, avec un compte de test authentifié :

1. Connexion OTP/Google réelle, kill/restart et restauration de session.
2. Création d’un vrai quiz/fiche/podcast, apparition dans le feed, pagination et changement des deux langues.
3. Suivi d’un créateur → contenu visible dans Abonnements ; commentaire/like/notification persistants.
4. Recherche Explorer → ouverture du bon contenu par ID ; Mes cours alimenté par les groupes et rattachements réels.
5. Sauvegarde → bibliothèque après redémarrage ; profil et quotas conformes aux réponses API.
6. Lecture d’un podcast avec progression effective ; mode avion → seules les vraies données déjà mises en cache restent visibles.
7. Répéter les parcours principaux sur simulateur iOS et appareil Android.

## Hypothèses et limites

- Le périmètre validé inclut les modifications de `klemi-mobile` **et** de `klemi-api`.
- Les doubles de test restent autorisés sous `test/` ; les mocks de production et les seeds de démonstration destinés à l’UI sont supprimés.
- Le cache hors ligne n’est pas un mock : il contient exclusivement des réponses API réelles et doit être présenté comme potentiellement ancien.
- Les modifications non commitées déjà présentes dans `klemi-api/src/modules/mobile-feed/` et `klemi-api/docs/files_sources/` sont des changements utilisateur à préserver, pas à écraser.
- Aucun déploiement, migration distante ou nettoyage de l’historique Git n’est effectué sans validation explicite ; les migrations restent additives et testées localement d’abord.
