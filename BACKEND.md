# SocietyOS on Firebase

Project: `gfgos-768a7`. Everything lives under `orgs/gfg-kiit/` in Firestore. No Cloud
Functions and no Cloud Storage, so the free Spark plan is enough.

## Go live (once)

1. **Firebase console → Authentication → Sign-in method**: enable **Google** and
   **Anonymous** (anonymous accounts are how visitors register for events without signing in).
   Under **Settings → Authorised domains**, add the web address the app is served from (for
   example your Vercel domain).
   For the Android app, add your debug and release **SHA-1** fingerprints under Project settings →
   Your apps → Android (`cd android && ./gradlew signingReport` prints them), then download the
   new `google-services.json` into `android/app/`. Without them Google sign-in fails on Android.
2. **Deploy the rules**, from the project folder:
   `npx firebase-tools deploy --only firestore:rules --project gfgos-768a7`
3. **Set up the data.** Edit `firebase/invites.json` (who gets which role on first sign-in), then:
   Firebase console → Project settings → Service accounts → **Generate new private key**.
   Save the downloaded file as `firebase/service-account.json` (git ignores it; never commit it).
   ```bash
   cd firebase
   npm install
   node bootstrap.mjs
   ```
   It ends with a check that lists each invited email and what it will become.
   It writes the organisation, the 15 domains and the 8 roles exactly as the app defines them,
   invites the people in `invites.json`, and **repairs data from the earlier setup script**:
   old domain ids (`tech-web` → `web`, and references to them), roles the app doesn't know,
   invites stored under the wrong key, people who already signed in and landed as applicants,
   and the visitors' copy of each public event. Safe to run again at any time.
4. **Build.** `flutter build web --release` (Vercel's `build.sh` does this) or
   `flutter build apk --release`. Firebase is the default; no flags needed.
5. Sign in as the President and add the remaining leads from **People → Add member**.

## How sign-in works

- Google only. Any address outside `@kiit.ac.in` is signed out again by the app, and the rules
  refuse any token without a verified `@kiit.ac.in` email.
- **Invites** (`invites/{email}`): a person added beforehand becomes a member with that role the
  first time they sign in. This also works after a web redirect sign-in.
- Anyone else lands on the join form; the request goes to their domain lead and the six core
  roles. Until accepted, they can read only their own record.
- **Suspended** accounts lose every read and write immediately and see the "account suspended"
  screen.

## Data layout and who can touch it

| Collection | Read | Write |
|---|---|---|
| `meta/org`, `domains`, `roles` | any campus account | bootstrap; recruitment switch and term handover by President/VP |
| `invites` | the invited person, President/VP | President/VP |
| `members` | active members (each person their own) | own profile; reviewers accept; suspend rules; President/VP roles |
| `applications` | the applicant, reviewers | applicant creates, reviewers decide |
| `tasks`, `events`, `attendance`, `announcements`, `meetings`, `vault`, `comments` | active members | by permission (see rules) |
| `files` | active members | uploader (≤ 700 KB, photos are shrunk in the app) |
| `expenses` | submitter, finance roles | submit as yourself; approvers can't approve their own or change the amount |
| `income`, `audit` | finance roles / President, VP | append-only |
| `notices` | the recipient | members create |
| `publicEvents` | **anyone** | organisers (copy of the event without budget, organisers, RSVPs or check-in secret); `guests` only with a registration |
| `registrations`, `registrationEmails` | the registering device, event managers | visitor batch: registration + one lock per email + seat count, all checked by the rules |

The app's queries ask only for what these rules allow (`lib/data/providers.dart`), because a
Firestore query fails outright if any document it could return is not readable.

## Visitor registration without Cloud Functions

One batch writes the registration (`{eventId}_{leader email}`), one lock per person
(`registrationEmails/{eventId}_{email}`) and `guests + 1` on `publicEvents/{eventId}`. The rules
check that the three agree, that the event is public, not cancelled or over, that the team size
fits, and that seats remain. A lock that already exists makes the batch fail, so nobody can be on
two teams. Cancelling is the same batch in reverse, allowed only from the device that registered.

## Files

Receipts and vault files are stored in Firestore itself (`files/{id}`, base64, at most 700 KB).
Photos are resized to 1600 px JPEG before upload. Large PDFs should be shared as links.

## Testing

- `flutter test`: app logic and every screen, on built-in sample data.
- `cd firebase && npm run test:rules`: the security rules against the Firestore emulator.
- Against emulators end to end: `npx firebase-tools emulators:start --only auth,firestore`,
  then `flutter run -d chrome --dart-define=USE_EMULATORS=true`.

## Known limits

- The rotating check-in code is checked in the app, so a determined member could compute it.
  Moving check-in to a Cloud Function (Blaze plan) closes that.
- The expense step order is checked in the app; the rules only stop self-approval and edits to
  the amount.
- New join requests show on reviewers' Home and the People badge, not as an inbox notice.
