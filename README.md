# My Activity

My Activity is a personal life-management app built with Flutter. It keeps your
daily plan, tasks, money, trips, documents and calendar in one place, and adds
live weather, smart suggestions and productivity analytics on top.

Almost everything is stored **on the device** (SQLite and shared preferences),
so the app works offline. Only the Daily Explorer travel log talks to a
server: a small self-hosted [PocketBase](https://pocketbase.io) backend.

---

## Contents

- [Features](#features)
- [Screens and navigation](#screens-and-navigation)
- [Architecture](#architecture)
- [Project structure](#project-structure)
- [Getting started](#getting-started)
- [Configuration (.env)](#configuration-env)
- [PocketBase backend](#pocketbase-backend)
- [Running, building and testing](#running-building-and-testing)
- [Troubleshooting](#troubleshooting)
- [Known limitations and roadmap](#known-limitations-and-roadmap)
- [Contributing](#contributing)
- [License](#license)

---

## Features

### Daily Explorer (home tab)
The first screen you see. A dashboard for "today".
- Today's plan: travel activities (flights, hotels, meetings, sightseeing,
  meals and more) with status and time.
- **Live weather** for where you are (device GPS, or your home location
  from `.env` when GPS is off or not allowed) from the free
  [Open-Meteo](https://open-meteo.com) API. No API key is needed.
- **Smart suggestions**, computed on the device from today's plan, the clock
  and the weather: "leave now" and flight reminders, schedule clashes, rain
  warnings for outdoor plans, heat advice, free-time ideas and meal breaks.
- Travel alerts and travel memories (photos and notes) synced with PocketBase.
- Quick actions: take a photo, refresh your location, add a quick note.

### Health & Training (side drawer)
For people who train seriously and travel often. Everything is computed on
the device and stored in the encrypted database.
- **Morning check-in** (30 seconds): sleep hours and quality, energy,
  muscle soreness, stress and optional resting heart rate.
- **Readiness score** (0 to 100) from the check-in, your resting heart rate
  against your own 7-day baseline, training load and jet lag, with the
  factors that pulled it down and what kind of session fits today.
- **Training log** for any sport: duration, effort (RPE 1 to 10), distance,
  pace and average heart rate. Session load = minutes x effort.
- **Training load**: this week vs your 4-week average (acute:chronic
  workload ratio), with sweet-spot and injury-risk zones, monotony warning
  and a 28-day chart. Unlocks after about 3 weeks of logging.
- **Hydration target** from body weight, today's training, the live weather
  temperature and flight time, with one-tap drink logging.
- **Jet lag planner**: pick a trip and the time difference, get a day-by-day
  plan (shift bedtime before you fly, light timing, in-flight tips, how many
  easy training days). "Use for my readiness" makes the score account for it.
- **Workouts on the road**: no-equipment hotel-room sessions picked by
  readiness and jet lag, plus a travel health checklist.

### Tasks and activities
- Create, edit and delete activities with title, description, category,
  priority (low, regular, high, urgent), due date and status.
- Change status (pending, in progress, completed, cancelled) in one tap.
- Search and filter, and see the full change history of every activity.

### Finances
- Record income and expenses with categories, notes and dates.
- Balance card, income and expense totals and a category breakdown chart.
- **Recurring transactions** (daily, weekly, monthly, yearly).
- Transaction details, edit history and a full transaction list.

### Budgets and trips
- Plan trips with a budget, currency, dates and destination.
- Per trip: overview, expenses, day-by-day itinerary and travel documents.
- Budget summary that shows spent vs. remaining (expenses in the trip's own currency).

### Calendar
- Month view (`table_calendar`) that shows your activities by due date.
- Add an event for any day straight from the calendar.

### Documents
- A personal document library (IDs, tickets, receipts, warranties).
- Pick a file or photo, give it a type and a description, and open or delete it later.

### Analytics
- Completion rate, week-over-week trend, current and best streak, best weekday.
- Lists open high-priority items and items that have gone stale.
- A 14-day "added vs. completed" chart (`fl_chart`).
- All numbers are computed on the device.

### Settings and profile
- Light, dark and system theme.
- "Use device location" switch (GPS on or off).
- Storage usage (databases and saved files).
- Profile with display name and profile photo, change password, sign out.
- Built-in documentation screen and a feedback link.

### Account (local sign-in)
- The app opens on a login screen. Sign up with name, email and password;
  you stay signed in until you sign out.
- Accounts live on this device only, in the phone's secure storage
  (Android Keystore / iOS Keychain), not in plain app settings. Passwords are
  stored as salted PBKDF2-SHA256 hashes (100,000 rounds), never as plain text.
- A wrong email and a wrong password show the same message. After 5 wrong
  passwords in a row, sign-in is locked for 30 seconds, doubling with each
  further miss up to 15 minutes (the lock survives a restart).
- Accounts from older builds are moved into secure storage automatically;
  you sign in once after updating.

### Data protection
- All local databases (tasks, money, trips, itinerary, documents list) are
  encrypted with SQLCipher (AES-256). The key is random, made on first start
  and kept in secure storage. Databases from older, unencrypted builds are
  converted on first start without losing data.
- Phone backups and device-to-device transfer of app data are switched off.

---

## Screens and navigation

After login, the home screen has a bottom navigation bar with five tabs. Each tab has its
own floating action button:

| Tab | What it shows | Action button |
| --- | --- | --- |
| Explorer | Daily dashboard, weather, suggestions | Camera / quick capture |
| Tasks | Activity list | Add task |
| Finances | Balance, transactions, charts | Add transaction |
| Budgets | Trips and trip budgets | Plan trip |
| Calendar | Month calendar | Add event |

The side drawer shows who is signed in and also opens **Health & Training**, **Documents**,
**Analytics**, **Settings** and **Sign out**.

---

## Architecture

```
┌──────────────────────────── Flutter UI ────────────────────────────┐
│  Screens / pages  ──►  Providers (ChangeNotifier, package:provider)│
└───────────────┬───────────────────────┬────────────────────┬───────┘
                │                       │                    │
  SQLite + SQLCipher (encrypted)  Secure storage /   HTTP services
   activities, transactions,    SharedPreferences   ┌───────┴────────┐
   history, trips, documents    accounts, DB key /  │ Open-Meteo     │
                                theme, photo path   │ (weather)      │
                                                    │ PocketBase     │
                                                    │ (Daily Explorer│
                                                    │  sync)         │
                                                    └────────────────┘
```

- **Feature-first folders.** Each feature in `lib/features/<name>/` keeps its
  own `models/`, `providers/`, `screens/` or `pages/`, `widgets/` and
  `services/`.
- **State management:** [`provider`](https://pub.dev/packages/provider). Every
  provider is registered once in `lib/main.dart` with `MultiProvider`.
- **Local storage:** SQLite encrypted with SQLCipher. Every database is opened
  through `SecureDatabase.open()` in `lib/core/storage/secure_database.dart`
  (`sqflite_sqlcipher` on Android / iOS / macOS, `sqflite_common_ffi` with the
  system SQLCipher library on Linux / Windows). Never call `openDatabase`
  directly. Secrets (database key, accounts, session) go through `SecureStore`
  (`flutter_secure_storage`). The main database `my_activity.db` is created
  and migrated by `lib/core/initialization/app_initializer.dart`
  (`databaseVersion` is the schema version). Trips have their own database in
  `lib/features/budgets/db/budgets_database.dart`.
- **Remote data:** `lib/features/daily_explorer/services/pocketbase_service.dart`
  (PocketBase SDK) and `weather_service.dart` (Open-Meteo over HTTP).
- **Pure logic is kept separate from widgets** so it can be unit-tested, for
  example `smart_suggestions.dart` and `home/services/productivity_insights.dart`.
- **Design system:** shared form widgets, colours, spacing and typography in
  `lib/core/design_system/forms/`, app themes in `lib/core/theme/`.
- **Auth:** `AuthGate` (in `main.dart`) shows the login screen until
  `AuthProvider` has a signed-in user. `UserProvider` (profile name and photo)
  follows `AuthProvider` through a `ChangeNotifierProxyProvider`.
- **Location:** `LocationService` asks `geolocator` for a GPS fix and falls
  back to the home location from `.env`. Results are cached for 5 minutes.
- **Configuration:** `flutter_dotenv` reads a bundled `.env` file at start-up.
  Every value has a safe default, so a missing key never crashes the app.

---

## Project structure

```
my_activity/
├── lib/
│   ├── main.dart                 # App entry: .env, database, providers, routes
│   ├── core/
│   │   ├── design_system/forms/  # ModernTextField, ModernDropdown, form theme
│   │   ├── initialization/       # SQLite schema and migrations
│   │   ├── security/             # Security config and helpers
│   │   └── theme/                # Light and dark themes
│   ├── features/
│   │   ├── activities/           # Activity model, enums, history, provider
│   │   ├── auth/                 # AuthGate, login, sign-up, AuthProvider
│   │   ├── budgets/              # Trips, trip expenses, itinerary, documents
│   │   ├── calendar/             # Calendar tab
│   │   ├── daily_explorer/       # Dashboard, weather, suggestions, PocketBase
│   │   ├── documents/            # Document library
│   │   ├── finances/             # Transactions, recurring items, charts
│   │   ├── home/                 # Home shell, task list, analytics
│   │   ├── profile/              # Profile page and UserProvider
│   │   └── settings/             # Settings, theme, in-app docs
│   ├── shared/                   # Logger, validators, shared services
│   └── widgets/                  # Reusable widgets (cards, backgrounds, ...)
├── test/                         # Unit and widget tests (mirrors lib/)
├── integration_test/             # On-device UI tests
├── backend/                      # PocketBase binary, schema and JS migrations
├── pb_migrations/                # Go-based PocketBase migrations (optional)
├── scripts/                      # setup_pocketbase.sh and helper scripts
├── assets/                       # Images and icons
├── .env.example                  # Template for your .env
└── pubspec.yaml
```

---

## Getting started

### 1. Requirements

| Tool | Version |
| --- | --- |
| Flutter SDK | 3.16 or newer (Dart 3) |
| Android Studio + Android SDK | For Android builds (min SDK 21) |
| Xcode + CocoaPods | For iOS / macOS builds (macOS only) |
| SQLCipher + libsecret (Linux desktop only) | `sudo apt install libsqlcipher-dev libsecret-1-dev libgtk-3-dev`. Without SQLCipher the Linux build still runs, but its databases are not encrypted. |
| Git | Any recent version |

Check your setup with:

```bash
flutter doctor
```

### 2. Get the code and packages

```bash
git clone https://github.com/hiroksarker/my_activity.git
cd my_activity
flutter pub get
```

### 3. Create your `.env`

The `.env` file is bundled as an asset, so **the build fails if it is
missing**. Copy the template (the file is git-ignored):

```bash
cp .env.example .env
```

Then edit the values you need (see the next section).

### 4. Run the app

```bash
flutter devices        # list emulators and phones
flutter run            # run on the default device
flutter run -d <device-id>  # or pick one
```

The app works without PocketBase. Only the Daily Explorer server sync needs it.

---

## Configuration (.env)

| Key | Default | What it does |
| --- | --- | --- |
| `POCKETBASE_URL` | `http://localhost:8090` | PocketBase server for Daily Explorer. On the Android emulator use `http://10.0.2.2:8090`; on a real phone use your computer's LAN IP, for example `http://192.168.1.10:8090`. |
| `HOME_LATITUDE` | San Francisco | Latitude used when GPS is off or not allowed. |
| `HOME_LONGITUDE` | San Francisco | Longitude used when GPS is off or not allowed. |
| `HOME_LOCATION_NAME` | `Home` | Name shown next to the weather. |
| `API_BASE_URL`, `API_HOST` | empty | Reserved for a future remote API. |
| `APP_SIGNATURE`, `SSL_PINNING_HASH_DEBUG`, `SSL_PINNING_HASH_RELEASE` | empty | Optional security settings for release builds. |
| `ENABLE_DEBUG_LOGGING` | `false` | Extra logging. |
| `ALLOW_DEBUG_MODE` | `false` | Allows debug-only features in release builds. Keep `false`. |

Never commit your real `.env`. It is also **bundled inside the app** as an
asset, so anyone who downloads the APK/IPA can read it. Put only public
settings here: never passwords, keystore passwords, PocketBase admin
credentials or private API keys.

---

## PocketBase backend

PocketBase is a single-file backend (database, auth and REST API). The app uses
three collections: `travel_activities`, `travel_alerts` and `travel_memories`,
plus the built-in `users` collection.

### Quick setup (macOS / Linux)

```bash
./scripts/setup_pocketbase.sh
```

The script downloads PocketBase into `backend/`, starts it on
`http://127.0.0.1:8090`, applies the migrations and creates a superuser. It
needs the superuser login in two environment variables (nothing is
hard-coded):

```bash
PB_ADMIN_EMAIL=you@example.com PB_ADMIN_PASSWORD='a long random password' \
  ./scripts/setup_pocketbase.sh
```

> **Never commit `backend/pb_data/`.** It holds every account, its password
> hash and the server's token-signing secrets. It is git-ignored.

### Manual setup

1. Download PocketBase for your OS from
   <https://github.com/pocketbase/pocketbase/releases> and put the binary in
   `backend/`.
2. Start it:
   ```bash
   cd backend
   ./pocketbase serve --http=0.0.0.0:8090
   ```
   Use `0.0.0.0` if a phone or emulator needs to reach it.
3. Open the admin panel at <http://localhost:8090/_/> and create an admin
   account.
4. Go to **Settings → Import collections** and import `backend/pb_schema.json`.
5. Set `POCKETBASE_URL` in `.env` and restart the app.

> **Tip:** Debug builds may use plain `http://` (for a local PocketBase).
> Release builds on Android only allow HTTPS, so put a real server behind
> HTTPS. iOS allows `http://` only for local network addresses.

---

## Running, building and testing

### Run

```bash
flutter run                 # debug
flutter run --release       # release mode on a connected device
```

### Build

```bash
flutter build apk --release        # Android APK  -> build/app/outputs/flutter-apk/
flutter build appbundle --release  # Android App Bundle for Google Play
flutter build ios --release        # iOS (on macOS, needs signing in Xcode)
flutter build macos | linux | windows  # desktop
```

### Test

```bash
flutter test                                   # all unit and widget tests
flutter test test/features/home                # one folder
flutter test --coverage                        # writes coverage/lcov.info
flutter test integration_test                  # on a device or emulator
flutter analyze                                # static analysis
```

Tests live in `test/` and mirror the `lib/` folders (for example
`test/features/finances/recurring_transactions_test.dart`). Pure logic such as
smart suggestions, productivity insights and recurrence rules has its own
unit tests; screens have widget tests.

---

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `No file or variants found for asset: .env` | Run `cp .env.example .env`. |
| Weather shows the home city, not where I am | Turn on location on the phone and allow it for the app (tap **Add Location** on the Explorer tab, or **Settings → Use device location**). |
| Weather shows the wrong home city | Set `HOME_LATITUDE`, `HOME_LONGITUDE` and `HOME_LOCATION_NAME` in `.env`. |
| Forgot the password | Accounts are local and can't be reset by email. Clear the app's data (or reinstall) to start over; this also deletes your local data. |
| Daily Explorer cannot reach the server | Check that PocketBase is running and that `POCKETBASE_URL` is reachable from the device (`10.0.2.2` on the Android emulator). |
| Signed out after updating | Expected once: accounts moved to secure storage. Sign in with the same email and password. |
| "Too many wrong attempts" | Wait for the time shown; the lock doubles with each further wrong password, up to 15 minutes. |
| Old data or schema errors after an update | The database migrates automatically. During development you can uninstall the app to start fresh. |
| Build errors after pulling | `flutter clean && flutter pub get`. |

---

## Known limitations and roadmap

- Accounts are local to the device; they are not synced to PocketBase, and
  all accounts on one phone share the same tasks and money data.
- There is no password reset (accounts are not linked to email).
- GPS shows "Current location" rather than a city name (no reverse geocoding).
- The web build is not supported, because `sqflite` has no web backend.
- Not built yet: notifications, other languages, backup / restore.
- The app has not yet been tested end to end on a real phone against a live
  PocketBase server.

---

## Contributing

1. Create a branch: `git checkout -b feature/my-change`.
2. Make your change and add or update tests.
3. Run `flutter analyze` and `flutter test`.
4. Open a pull request with a short description and screenshots for UI changes.

## License

MIT. See [LICENSE](LICENSE).
