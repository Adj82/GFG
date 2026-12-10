# SocietyOS · GFG KIIT

One app to run the GFG KIIT Student Chapter: tasks, events with live check-in, funds with a
multi-step approval chain, announcements, meetings, people and recruitment, analytics, an
all-domains overview for the core team, and a term handover that keeps everyone's history.

Runs on **Firebase** (Google sign-in limited to `@kiit.ac.in`, Firestore). Works on the free
Spark plan: no Cloud Functions or Cloud Storage needed. Going live: [BACKEND.md](BACKEND.md).

## Two doors

- **Visitors** (not signed in) land on the public home: live and upcoming events with
  registration (solo or teams), a Study tab featuring [KIIT Katalog](https://kiitkatalog.gfgkiit.in/),
  and a snake game on the contribution graph. **Member login** is on every tab.
- **Members** tap *Continue with Google*. Core members and leads added beforehand get their role
  on first sign-in; everyone else picks a domain and waits for the domain lead or the core team
  to accept them.

## Who can do what

| | President, VP | Tech / Event / Sponsorship / Marketing Head | Domain lead | Member |
|---|---|---|---|---|
| Treasury, all-domains overview | ✓ | ✓ | | |
| Accept join requests | all | all | own domain | |
| Suspend accounts | anyone | anyone | members of own domain | |
| Log income, pay reimbursements | ✓ | | | |
| Add members, change roles, term handover | ✓ (handover: President) | | | |

Enforced by `firestore.rules`; the app mirrors it in `lib/domain/access.dart`.

## Run and test

```bash
flutter pub get
flutter run -d chrome            # real Firebase project (lib/firebase_options.dart)
flutter test                     # 57 tests on built-in sample data, never touches Firebase
cd firebase && npm install && npm run test:rules   # 17 security-rules tests on the emulator
```

Offline preview with sample data and one-tap demo accounts:
`flutter run --dart-define=USE_FIREBASE=false --dart-define=DEMO_MODE=true`.

## Structure

```
lib/
  app/        shell, router with sign-in guards, build flags (env.dart)
  core/       design system: theme, palette, widgets, formatting, error messages
  data/       models, Repository/AuthRepository, Firestore + on-device implementations,
              visitor-area store (public_events.dart), providers, sample data for tests
  domain/     roles and permissions as data, chapter setup, Access, expense rules,
              check-in codes, actions
  features/   one folder per module (home, tasks, events, funds, people, guest, ...)
firebase/     bootstrap.mjs (one-time setup and repair), invites.json, rules tests
tool/         export_bootstrap.dart (writes firebase/bootstrap.json from the app's definitions)
test/         unit, flow and full-app tests
```
