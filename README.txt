AL JAFFER PUBLIC MIDDLE SCHOOL - UPDATED SOURCE PACKAGE

Included:
- lib/main.dart
- lib/firebase_options.dart
- pubspec.yaml

Changes made from the supplied source:
1. Added the dependencies already imported/used by the app.
2. Connected Firebase initialization to the supplied DefaultFirebaseOptions.
3. Improved CSV import so quoted commas in names/fields are handled.
4. Attendance screens now show Present, Absent and Unmarked separately.
5. Attendance can be marked directly as Present or Absent.
6. Bulk absent SMS now targets only students whose attendance is marked Absent.
7. Daily PDF/CSV exports use the explicit attendance status and include Unmarked counts.
8. Delete All School Data now also removes attendance_records.

IMPORTANT LIMITATIONS / SETUP:
- This package contains source files, not a verified APK. Flutter/Dart SDK was not available in the review environment, so flutter pub get, flutter analyze and Android build could not be run.
- Open the project in your Flutter environment, run `flutter pub get`, then `flutter analyze` and test on a device.
- The Firebase options file must match your Firebase Android app. Confirm the Android google-services.json / Gradle Firebase setup in the full project.
- The current login design stores admin PIN and teacher passwords in Firestore as plain text. Do not deploy for real student/teacher data until authentication is moved to Firebase Authentication or a trusted backend and Firestore Security Rules are properly configured.
- Camera management currently saves camera settings and tests TCP port reachability only. It does NOT display live RTSP video and does NOT perform face recognition. Those require a separate secure streaming/inference design and consent/privacy safeguards, especially because this is a school and children are involved.
- Camera username/password are currently stored in Firestore in the supplied design. Do not use this in production without moving secrets to a protected backend/secret store and restricting access.
- Keep real student records and biometric data private. Do not upload them to a public repository.
