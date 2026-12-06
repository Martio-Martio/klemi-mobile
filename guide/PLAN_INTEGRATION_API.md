# Guide d’intégration mobile — `klemi-mobile` et `klemi-api`

Dernière mise à jour : 2026-12-06 — remplacement des données de démonstration par les contrats API réels, cache hors ligne et lecteur podcast.

## État actuel

`klemi-api` est l’unique source de vérité des contenus et des données utilisateur. Les pages mobiles exposent des états de chargement, de contenu, vide ou d’erreur avec possibilité de réessayer. Les fixtures et `MockClient` sont conservés uniquement sous `test/` pour vérifier les contrats et les pannes.

Le branchement est additif côté backend sous `/api/mobile/*` et `/api/mobile-auth/*` ; les contrats web existants ne sont pas modifiés par cette intégration.

## Configuration et transport

`ApiUrl.baseUrl` est configuré au lancement :

```bash
flutter run --dart-define=API_BASE_URL=http://localhost:7501/api
flutter run --dart-define=API_BASE_URL=https://teach-me-api-development.up.railway.app/api
flutter run --dart-define=API_BASE_URL=https://api.klemi.ci/api
```

Sans option, la dev Railway est utilisée. Il n’existe aucun flag de données de démonstration.

`ApiClient` fournit :

- `Authorization: Bearer` et une tentative unique de refresh/rejeu après 401 ;
- `x-device-id`, `x-device-name`, `x-platform`, `x-language` et `x-language-audio` ;
- les méthodes JSON et multipart partagées ;
- la conversion des erreurs NestJS en `ApiException`.

Les jetons sont stockés dans `AuthStorage` via `flutter_secure_storage`. Les préférences et caches JSON utilisent `SharedPreferences`.

## Langues

Deux préférences distinctes sont transmises aux endpoints de feed, de recherche et de génération :

| Préférence | Valeurs | Contenus concernés |
| --- | --- | --- |
| `langue` / `lang` | `fr`, `en` | Quiz et fiches |
| `langueAudio` / `langAudio` | `fr`, `en`, `bm`, `sus`, `ful` | Podcasts |

Le client utilise `Langue.id`, pas le code court d’affichage. Les textes pouvant contenir `ɛ ɔ ɓ ɗ ŋ` doivent utiliser `AppTheme.famillesSecours`.

## Contrats branchés

### Authentification

`MobileAuthApi` couvre l’inscription, la connexion, la vérification et le renvoi OTP, le refresh et le logout. Une vérification aboutit à une vraie session avant l’ouverture de `AppShell`. Un jeton temporaire absent ou une session expirée ne donne aucun accès de secours.

### Feed et quiz

`MobileFeedApi` et `FeedRepository` couvrent :

- `GET /mobile/feed?tab=pour-toi|mes-cours|abonnements&cursor=&limit=&lang=&langAudio=` ;
- `GET /mobile/feed/:id` pour les ouvertures par identifiant et les deep links ;
- `POST /mobile/feed/:id/answer` avec `answerIndex` ;
- like/unlike avec `POST`/`DELETE /mobile/feed/:id/like` ;
- sauvegarde avec `POST /mobile/feed/:id/save`.

La correction, l’explication et les points d’un quiz viennent exclusivement de la réponse serveur. En cas d’échec, le choix est réinitialisé et aucun point n’est attribué localement. `ResultatPage` utilise les compteurs de la série réellement jouée.

### Social et notifications

`SocialApi` couvre :

- profils et contenus de créateurs avec pagination ;
- follow/unfollow et synchronisation de `/mobile/me/following` ;
- likes persistants ;
- commentaires typés par `TypeContenu`, avec total, pagination et auteur du profil connecté ;
- notifications, nombre de non-lues et marquage comme lu ;
- enregistrement et suppression des jetons push.

Les mises à jour optimistes ont un rollback en cas d’erreur. Les notifications push utilisent FCM lorsque la configuration native est présente ; sinon le service reste inerte sans bloquer l’application.

### Explorer et Mes cours

`ExplorerApi` consomme `GET /mobile/explore` pour les créateurs et tendances, puis `GET /mobile/explore/contents` pour la recherche, les filtres et la pagination. L’ouverture d’un résultat passe par `FeedRepository.assurerContenu(id)`.

`CoursApi` consomme `GET /mobile/me/courses`. Les groupes, enseignants, chapitres, contenus et progressions viennent des memberships et rattachements backend ; aucun chapitre n’est créé côté client.

### Profil, bibliothèque et paramètres

`ProfileApi` et `ProfileRepository` couvrent :

- `GET /mobile/me` et `PATCH /mobile/me/profile` ;
- préférences avec `PATCH /mobile/me/preferences` et corps `{ data: patch }` ;
- bibliothèque hydratée et paginée via `GET /mobile/me/library` ;
- certificats via `GET /mobile/me/certificates` ;
- quotas séparés par type via `GET /mobile/me/generation-quota` ;
- ping de série via `POST /mobile/me/streak/ping`.

Les valeurs du profil démarrent à neutre. Les erreurs sont visibles et la déconnexion vide les données et caches utilisateur.

### Création

`CreationApi` prend en charge les sources fichier, texte, images et YouTube selon le type demandé. Les images conservent leur ordre et sont compressées si nécessaire. La langue envoyée dépend du type : lecture pour quiz/fiche, audio pour podcast.

`SuiviJobsProvider` suit les traitements asynchrones dans tous les onglets. Seuls les descripteurs légers des jobs sont persistés ; les textes sources, URLs et chemins de fichiers ne le sont pas. À la complétion, le contenu réel est résolu puis inséré dans le feed.

### Forfaits et paiement

`BillingApi` charge les tarifs via `GET /mobile/plans`, lance le checkout Flex Transfer et consulte son statut. Orange Money, MTN MoMo, Moov Money et Wave sont proposés. Un paiement confirmé recharge le profil et les quotas ; aucun forfait n’est changé localement sans confirmation serveur.

### Podcasts

`PodcastItem.audioUrl` est inclus dans le parsing et la sérialisation du cache. `CartePodcast` utilise un `LecteurPodcast` injectable, adapté à `just_audio` en production : lecture/pause, flux de position et de durée, seek ±15 s, vitesse et transcript synchronisé.

Une URL absente ou illisible produit un état d’erreur explicite. La progression n’est jamais simulée. Le partage natif et le téléchargement restent explicitement indisponibles.

## Cache et hors ligne

- `FeedRepository` conserve jusqu’à 20 contenus réels par onglet dans `SharedPreferences`.
- `BibliothequeRepository` conserve les entrées sauvegardées avec leur `FeedItem` hydraté.
- Après une panne, seules des réponses API déjà reçues peuvent être restaurées ; l’erreur reste disponible pour signaler un contenu potentiellement ancien.
- Les caches sont vidés à la déconnexion.
- `OfflineQueue` fournit la persistance et le rejeu ordonné des actions différables. Les opérations exigeant une réponse serveur immédiate ne sont pas confirmées hors ligne.

## Tests et validation

```bash
flutter pub get
flutter analyze
flutter test
```

Les tests utilisent des payloads représentatifs des DTO NestJS et des `MockClient` injectés. Ils couvrent notamment les erreurs, les états vides, la pagination, les rollbacks, les caches, les contrats de langue, les créations, la bibliothèque et le lecteur podcast.

Côté API, les modules mobiles modifiés doivent passer leurs tests Jest ciblés, puis :

```bash
npm run test
npm run build
npm run lint
```

La validation automatisée ne remplace pas le scénario réel : authentification et restauration de session, création et apparition dans le feed, interactions persistantes, recherche et ouverture par ID, cours et bibliothèque, lecture d’un vrai flux audio, mode avion et parcours sur iOS/Android. Une validation Railway dev suppose que la version correspondante y est déployée ; aucun déploiement ni migration distante ne fait partie de l’exécution locale.

## Limites explicites

- Le partage natif, le téléchargement des podcasts et certains exports/transformations de fiches ne sont pas encore intégrés.
- Le badge notifications n’est pas synchronisé en temps réel par SSE ; les endpoints HTTP restent la source utilisée.
- Les traductions complètes de toutes les chaînes d’interface ne sont pas terminées, même si les contenus multilingues et les polices de secours sont pris en charge.
- Les vérifications matérielles (caméra, galerie, audio, push et mode avion) exigent un simulateur ou un appareil configuré et un compte de test réel.
