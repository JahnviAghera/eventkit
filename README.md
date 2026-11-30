# EventKit

EventKit is a Flutter foundation for community event management: multi-organization tenancy, phone OTP authentication, event discovery, per-event modules, Firebase security rules, Cloud Functions and a mobile-first web shell.

> Firebase credentials are deliberately not committed. Configure a Firebase project before running; the checked-in sample data is for emulator/demo seeding, not production credentials or payments.

## Project structure

- `lib/` Flutter app, routing, Riverpod providers and feature screens
- `firestore.rules`, `firestore.indexes.json` tenant-scoped data access
- `functions/` Cloud Functions v2 for invite lifecycle, passes, PDF receipts and reminders
- `tests/` Firestore rules emulator tests
- `seed/` two sample organizations and sample events
- `assets/i18n/` English, Hindi and Gujarati string catalogs

## Requirements and setup

1. Install Flutter stable, Node.js 20, Firebase CLI and FlutterFire CLI.
2. Create a Firebase project; enable Phone authentication, Firestore, Storage, Cloud Messaging and Functions. Configure authorized phone numbers/providers and billing where required.
3. From the project root run `flutterfire configure` and add Android `google-services.json`, iOS `GoogleService-Info.plist`, and the generated web Firebase initialization. The app uses `Firebase.initializeApp()` and needs platform Firebase configuration.
4. Review `.firebaserc` and set your project: `firebase use --add`. Do not deploy the example alias without confirming the target project.
5. Install Flutter packages with `flutter pub get`; run native app `flutter run` or web `flutter run -d chrome`.
6. Firebase Phone Auth requires platform setup: Android SHA fingerprints, iOS URL scheme/APNs settings, and authorized web domains/reCAPTCHA. Use Firebase test phone numbers during development.

## Local Firebase emulators and tests

Start the emulators with `firebase emulators:start --only auth,firestore,functions,storage`. Run rules tests with `cd tests && npm install && npm test`. Tests verify that users in one tenant cannot read another tenant's event and that member roles cannot create events.

Deploy rules/indexes with `firebase deploy --only firestore:rules,firestore:indexes`. Install/build functions with `cd functions && npm install && npm run build`, then deploy via `firebase deploy --only functions`.

## Sample data

`seed/sample-data.json` contains Sunrise Community and Shree Ganesh Society with sample events. After configuring application default credentials, run `cd seed && npm install && npm run seed`. Seed documents are public demo fixtures; create proper membership records from an authenticated admin before using the app. Never use sample identifiers or account information as production data.

## Web and PWA hosting

Build using `flutter build web --release`; Firebase Hosting serves `build/web`, rewrites deep links to the Flutter app and includes `web/manifest.json` as the installable-web-app manifest. Deploy with `firebase deploy --only hosting`. Set up Firebase Hosting with the same Firebase project. Event URLs use `/events/:id`; phone-browser access still requires Firebase Auth and Firestore rules. Web camera-based QR scanning is intentionally omitted.

## Rebranding

Organization name, logo URL, brand and accent colors, UPI ID and default locale belong to organization documents. Replace app metadata/icons and PWA manifest branding for a white-label deployment. Never commit secrets, private signing keys, service account JSON or real payment credentials.

## Security and production checklist

Firestore rules are the enforcement boundary, not the Flutter UI. Test rule changes in the emulator before deployment. Review callable Functions authorization, App Check, quotas, storage rules, retention, privacy/consent, and notification preferences before production. Payment status must be verified by a trusted payment provider or authorized desk user; client-submitted status is not proof of payment. Enable App Check and least-privilege IAM, restrict CORS and Storage paths, and audit exports and signed receipt URLs. Configure Cloud Messaging and localized notification templates separately.

## Current implementation scope

This repository establishes the runnable app shell and production-oriented Firebase foundation. OTP sign-in, organization creation, tenant-scoped event streams/details, deep links, Functions, security rules, sample fixtures, localization catalogs and emulator tenant tests are included. The broader product brief (full RSVP, payments integrations, volunteer desk/offline mutation queue, gallery uploads, directory/tree, tasks, exports, admin workflows, accessibility/elder mode, and complete translations) is not yet implemented end-to-end. Treat this as a foundation, not a finished production platform; those features require implementation and verification before launch.
