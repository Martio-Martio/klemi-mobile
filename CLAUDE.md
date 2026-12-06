# CLAUDE.md

This file provides guidance to Claude Code when working with code in this repository.

## Project

Klemi Mobile — a Flutter app (package name `klemi`, Dart SDK `^3.9.2`) with a native vertical feed of educational quizzes, revision sheets (`fiches`) and podcasts. Content supports French, English, Bamanankan, Soso and Pular.

The reference design is the canvas **« Klemi Mobile — Feed »**. Screen numbers (1.1 → 3.4) from that canvas are referenced in page comments — keep that mapping in sync when editing or adding a page.

## Common commands

```bash
flutter pub get          # install dependencies
flutter run              # run on the connected device/emulator (portrait only)
flutter analyze          # static analysis (uses analysis_options.yaml)
flutter test             # run all tests under test/
flutter test test/feed_repository_test.dart
flutter pub run flutter_launcher_icons
```

`analysis_options.yaml` excludes `build/`, `android/`, `ios/`, `web/`, `windows/`, `macos/` and `linux/` from analysis — do not lint-fix files under those directories.

## Architecture

### Entry point and shell
- `lib/main.dart` locks portrait orientation, configures `EasyLoading`, connects the API callbacks and wraps the app in `ChangeNotifierProvider<AppState>`.
- `lib/splash_screen.dart` restores the persisted session, loads the profile when authenticated, then routes to `ConnexionPage` or `AppShell`.
- `lib/Pages/app_shell.dart` owns the five tabs — Feed, Explorer, Créer, Biblio, Profil — in an `IndexedStack`. It also owns content deep links and the global `SuiviJobsProvider` for asynchronous creations.

### State and persistence
- `lib/Providers/app_state.dart` is the global `ChangeNotifier`. Profile values start neutral and are populated from `GET /mobile/me`; logout clears user data and repositories.
- `AuthStorage` stores access/refresh tokens with `flutter_secure_storage`. `SharedPreferences` stores lightweight preferences and JSON caches, never tokens.
- `FeedRepository`, `ExplorerRepository`, `CoursRepository`, `ProfileRepository` and `BibliothequeRepository` own their respective API state, loading/error states and pagination.
- Two separate “niveau” concepts coexist: `niveau` is the gamification tier, while `niveauEtudes` is the school level from `Configuration/matieres.dart`. Do not conflate them.

### API and content
- `ApiClient` is the single HTTP entry point: bearer token, device/language headers, refresh/retry and `ApiException` parsing.
- `ApiUrl.baseUrl` defaults to Railway dev and is overridden with `--dart-define=API_BASE_URL=…`.
- `lib/Models/feed_item.dart` defines `FeedItem` → `QuizItem` / `FicheItem` / `PodcastItem`, including JSON round-trips for cached API responses. `PodcastItem.audioUrl` drives real playback through `just_audio`.
- `lib/Models/social.dart` defines creator, content summary, course, comment and notification models parsed from API DTOs.
- There are no production mock repositories or demo fallbacks. HTTP doubles and fixtures belong exclusively under `test/`.
- `lib/Configuration/dbhelper.dart` is unused legacy sqflite code from an older project. Do not extend it.

### Offline behavior
- `FeedRepository` persists at most 20 real API items per tab. `BibliothequeRepository` persists hydrated saved entries.
- Cached responses may be shown after an API failure, with the error still exposed so the UI can mark them as potentially stale.
- `OfflineQueue` persists and replays deferrable actions in order. Operations requiring a server result, such as quiz correction, must show an error and retry rather than fabricate success.

### Naming convention
Domain and UI names are French (`KlemiBouton`, `carte_feed.dart`, `matieres`, `forfait`, `suivis`, `connecte`), while framework primitives stay English. Use `carte_*.dart` for feed cards, `*_page.dart` for routes and `KlemiXxx` for reusable widgets.

Top-level directories under `lib/` are PascalCase; file names are snake_case.

### Design system
- `lib/Configuration/app_theme.dart` is the source of truth for colors, radii and Material 3 `ThemeData`. Use named constants instead of new hard-coded values.
- Lato does not render `ɛ ɔ ɓ ɗ ŋ`. Any `Text` that may display translated content must set `fontFamilyFallback: AppTheme.famillesSecours`.
- Prefer extending `lib/Widgets/klemi_widgets.dart`, `barre_navigation.dart`, `carte_feed.dart`, `ligne_contenu.dart` and `langue_widgets.dart` over ad-hoc widgets.

### Languages
`lib/Configuration/langues.dart` is canonical. Use the API `id` (`fr`, `en`, `bm`, `sus`, `ful`), not the display `code`. Reading languages are restricted to fr/en; audio languages include all five. `languesBientot` contains read-only coming-soon languages.

## Branches

The integration branch for PRs is `devJeanLouisAGOUSSI`. Developer branches are named `dev<Name>`.
