# Firebase production security and release checklist

This document describes the required next steps before real student or staff data is entered. It is intentionally a checklist, not a claim that the current app is already production-secure.

## Current implementation status

- Flutter client connects to the Firebase project configured in `firebase_options.dart`.
- Admin login currently compares a PIN stored in Firestore.
- Teacher login currently reads teacher documents and compares a password field stored in Firestore.
- Teacher permissions are currently enforced in the Flutter UI. UI checks are not a security boundary.
- Camera entries are currently stored in Firestore, including connection credentials.
- Face Scan uses ML Kit face detection. It draws boxes around faces but does not identify a student.
- CCTV setup currently tests whether a network port is reachable. It does not decode RTSP video or mark attendance.

## Required before production

1. **Back up existing data.** Export Firestore collections and keep the backup outside the public repository.
2. **Enable Firebase Authentication.** Use a managed sign-in method. Do not keep PINs or passwords in Firestore documents.
3. **Create the first administrator securely.** Create the admin account in Firebase Authentication using a trusted, private process. Assign the admin role through a trusted Admin SDK environment, never from the client app.
4. **Migrate teacher accounts.** Create one Firebase Auth identity per teacher. Store only the Auth UID and non-secret profile/permission data in the teacher document. Require password reset or a secure invitation flow; do not copy plaintext passwords into Auth or log them.
5. **Enforce roles in Firestore Security Rules.** Rules must verify `request.auth`, the caller's role, and the assigned class. Teachers must only read/write the records their role permits. Students, attendance, teacher profiles, settings, and camera configuration need separate policies.
6. **Test rules in the Firebase Emulator Suite.** Test unauthenticated access, admin access, teacher access to their own class, cross-class access, and attempted privilege escalation.
7. **Move camera secrets out of Firestore client-readable documents.** Use a trusted backend or a secure camera gateway. Never expose RTSP credentials to teacher accounts or public clients.
8. **Protect children's data.** Collect only necessary fields, restrict access, obtain guardian consent where required, define retention/deletion periods, and do not use face recognition until the school has a lawful basis, consent process, secure storage, and a manual correction path.
9. **Enable Firebase App Check** after the app is registered and tested on supported platforms.
10. **Review backups, monitoring, and recovery.** Test restoring data before launch.

## Important migration warning

Do not deploy blanket restrictive Firestore rules against the current app without first migrating its login flow. The current client does not establish a Firebase Auth session, so secure rules would block its existing reads and writes. Conversely, leaving the database open to make the current login work exposes student and staff data.

## Android release requirements

The repository snapshot used for this review does not contain an `android/` platform directory or Android Firebase configuration file. Generate/restore the Android project using Flutter tooling, register the Android app in Firebase, and add the correct `google-services.json` locally (do not commit signing keys). Configure release signing with a private key kept outside GitHub.

## Verification status

The current editing environment does not have the Flutter or Dart SDK installed. The GitHub Actions workflow added in this branch will run `flutter pub get` and `flutter analyze` when pushed to GitHub. Android build and device testing still require the complete Flutter platform project and a configured Android build environment.
