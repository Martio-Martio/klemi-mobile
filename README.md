# Klemi Mobile (Flutter)

Application mobile native Klemi : feed vertical de quiz, fiches de révision et podcasts, avec contenus en français, anglais, bamanankan, soso et pular. L’application consomme `klemi-api` comme unique source de vérité ; aucune fixture de production n’alimente les écrans.

Le design de référence est le canvas « Klemi Mobile — Feed ». Les numéros d’écrans 1.1 à 3.4 sont repris dans les commentaires des pages.

## Lancer et vérifier

```bash
flutter pub get
flutter run
flutter analyze
flutter test
```

Pour un test ciblé :

```bash
flutter test test/feed_repository_test.dart
```

Les doubles HTTP et les fixtures sont réservés à `test/`. L’application n’a pas de mode de données de démonstration.

## Environnements API

L’URL de base est injectée avec `--dart-define=API_BASE_URL=…`. Sans cette option, l’application utilise la dev Railway.

| Environnement | URL | Commande |
| --- | --- | --- |
| Dev Railway | `https://teach-me-api-development.up.railway.app/api` | `flutter run` |
| Production | `https://api.klemi.ci/api` | `flutter run --dart-define=API_BASE_URL=https://api.klemi.ci/api` |
| Locale | `http://localhost:7501/api` | `flutter run --dart-define=API_BASE_URL=http://localhost:7501/api` |

L’ancienne URL `https://api2-dev.klemi.ci/api` est dépréciée. Pour la cible locale, démarrer d’abord `klemi-api` et ses dépendances PostgreSQL/Redis.

## Architecture

```text
lib/
  main.dart                      # orientation, Provider, client API et services au démarrage
  splash_screen.dart             # restauration de session puis Connexion ou AppShell
  Configuration/                 # thème, langues, matières et client HTTP
  Models/                        # FeedItem et modèles sociaux
  Providers/
    app_state.dart               # session, préférences et progression synchronisées
    job_tracker_provider.dart    # suivi des créations asynchrones
  Services/                      # contrats HTTP, stockage sécurisé, audio et hors ligne
  Repositories/                  # état et cache du feed, Explorer, cours, profil, biblio
  Widgets/                       # design system et gabarits partagés
  Pages/
    Auth/                        # inscription, connexion, OTP et langues
    Feed/                        # Pour toi, Mes cours, Abonnements et cartes
    Explorer/                    # suggestions, recherche, filtres et tendances
    Creer/                       # génération de quiz, fiches et podcasts
    Profil/                      # profil, bibliothèque, forfaits et paramètres
    Social/                      # créateurs, commentaires et notifications
```

`ApiClient` centralise l’authentification, le rafraîchissement de session, les en-têtes de langue et les erreurs API. Les jetons sont conservés dans `flutter_secure_storage`. `SharedPreferences` contient uniquement les préférences légères et les caches JSON, jamais les jetons.

## Intégrations réelles

- Authentification OTP et Google, restauration et rafraîchissement de session.
- Feed paginé par curseur, filtres distincts pour la langue de lecture et la langue audio, ouverture d’un contenu par identifiant.
- Réponses de quiz, correction, explication et points fournis par le serveur ; aucune attribution locale de secours.
- Suivis, likes, sauvegardes, commentaires et notifications persistés par l’API.
- Explorer et Mes cours alimentés par les endpoints mobiles, y compris les rattachements réels aux groupes.
- Profil, quotas, certificats, préférences, bibliothèque et forfaits issus de l’API.
- Créations asynchrones suivies dans tous les onglets, avec restauration des descripteurs légers après redémarrage.
- Podcasts lus avec `just_audio` : lecture/pause, durée et position réelles, navigation, vitesse et transcript synchronisé.

## Hors ligne et erreurs

Le feed conserve jusqu’à 20 réponses API par onglet et la bibliothèque conserve ses entrées hydratées. En cas de panne, ces données réelles déjà reçues peuvent rester visibles avec une erreur signalant qu’elles peuvent être anciennes. Aucun contenu de remplacement n’est inventé.

`OfflineQueue` fournit la persistance et le rejeu ordonné des actions différables. Les parcours qui exigent une réponse du serveur, notamment la correction d’un quiz, affichent une erreur et permettent de réessayer plutôt que de simuler un succès.

Le partage natif, le téléchargement des podcasts et certains exports ou transformations de fiches restent explicitement indisponibles tant que leur intégration n’est pas livrée.

## Conventions

- Noms de domaine et d’UI en français, primitives de framework en anglais.
- Dossiers de `lib/` en PascalCase et fichiers en snake_case.
- Couleurs et rayons via `AppTheme`.
- `fontFamilyFallback: AppTheme.famillesSecours` sur les textes susceptibles d’afficher `ɛ ɔ ɓ ɗ ŋ`.
- Langues API via `Langue.id` (`fr`, `en`, `bm`, `sus`, `ful`), jamais via le code d’affichage.
