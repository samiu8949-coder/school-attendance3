# School Attendance App — Review Notes

This review is based on the current `main.dart`, `firebase_options.dart`, `face_detection_screen.dart`, and `pubspec.yaml` in this repository.

## Changes made on `work/login-error-handling`

- Admin and teacher login now catch Firebase/network errors and show a user-friendly message.
- Loading state is reset in a `finally` block, including when a request fails.
- Repeated login taps are ignored while a login request is running.
- Login text controllers are disposed when the login screen is removed.
- A failed PIN message no longer reveals the default PIN.

## Important issues to resolve before real school use

1. **Authentication is not secure yet.** The current admin PIN is stored in Firestore and defaults to `1234`; teacher passwords are stored as plain text in teacher documents. Replace this with Firebase Authentication and server-enforced role/permission checks. Do not use this login design for real student records.
2. **Firestore rules are required.** The repository does not currently include a `firestore.rules` file. Do not deploy permissive rules. Rules must restrict student, teacher, attendance, settings, archive, and report access by authenticated role and assigned class.
3. **Client-side permissions are not security controls.** Hiding buttons or checking `canEditStudent` in Flutter does not stop a modified client from reading or changing Firestore data. Enforce all permissions in Firestore rules or trusted backend code.
4. **Face Scan currently detects faces only.** ML Kit draws boxes around faces; it does not identify a student or mark attendance. Do not describe this feature as face recognition.
5. **Protect children's data.** Student names, B-Form numbers, phone numbers, photos, attendance and any future face templates are sensitive. Keep real records out of this public GitHub repository, restrict access, obtain appropriate guardian consent for biometric processing, and define retention/deletion rules.
6. **Android build setup is incomplete in the repository tree.** The current branch does not contain the Android platform directory or an Android Firebase configuration file. A complete Android build and device test cannot be verified from this repository snapshot alone.

## Validation status

The login changes have been committed, but a Flutter analyzer run, automated tests, and Android build have **not** been run in this environment. Treat this as a source-level improvement, not a release-ready build.
