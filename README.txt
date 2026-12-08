BUILD THE APK
1. Install Flutter + Android Studio. Run: flutter create school_attendance
2. Copy pubspec.yaml and lib/main.dart from this folder into that project (replace).
3. console.firebase.google.com -> new project -> add Android app (package name = the one in
   android/app/build.gradle, applicationId) -> download google-services.json -> android/app/
   Enable Authentication > Email/Password, and create a Firestore database.
4. Easiest setup: run "dart pub global activate flutterfire_cli" then "flutterfire configure".
5. In android/app/src/main/AndroidManifest.xml add above <application>:
   <queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
   <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="tel"/></intent>
   <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="sms"/></intent></queries>
6. flutter pub get && flutter build apk --release
   APK: build/app/outputs/flutter-apk/app-release.apk  -> send to phones and install.
7. Firestore rules (Rules tab): allow read, write: if request.auth != null;
