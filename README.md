# Al Jaffer Public Middle School - Attendance App

Flutter + Firebase school attendance management application.

## Current modules

- Admin and teacher login screens
- Teacher profiles and class-based UI permissions
- Student records and class filters
- Manual daily attendance and saved attendance reports
- Weekly, monthly, and yearly attendance summaries
- PDF and CSV export/import
- Absent-student SMS launching through the device
- Camera capture with ML Kit face detection (face boxes only; no identity recognition)
- IP camera configuration and basic network-port reachability check (not an RTSP video client)

## Development setup

1. Install the Flutter stable SDK and Android Studio.
2. Restore the complete Flutter project, including the Android platform directory.
3. Run `flutter pub get`.
4. Register the Android application in the Firebase project and generate the platform configuration with FlutterFire CLI.
5. Run `flutter run` on a physical Android device for camera testing.

## Important security notice

Do not use real student or staff information until Firebase Authentication and Firestore Security Rules have been implemented and tested. The current app's PIN/password checks and permission flags are client-side and are not secure database authorization. Read [FIREBASE_PRODUCTION_CHECKLIST.md](FIREBASE_PRODUCTION_CHECKLIST.md) and [SECURITY_AND_REVIEW_NOTES.md](SECURITY_AND_REVIEW_NOTES.md) before deployment.

Never commit signing keys, private credentials, student photos, B-Form/CNIC data, or production exports.

## Development branch

The current review and hardening work is being prepared on `work/login-error-handling`. It has not been merged into `main`.

## Automated checks

GitHub Actions runs dependency resolution and Dart/Flutter static analysis on pushes and pull requests. Tests run automatically when test files are added. Android APK builds still require the complete Android platform project and release configuration.
