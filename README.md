# Kavinesh Polymers – Mobile App (Phase 1)

Two parts:

1. `api/`  – PHP REST API. Upload this folder INSIDE your online web-app folder (the same folder that holds `db.php`).
   It reuses your existing `db.php`, so the app and the website read/write the SAME live database.
   Test in a browser: `https://YOUR-DOMAIN/kavinesh_invoice/api/index.php?r=ping`  → should show `{"ok":true,...}`
2. `kavinesh_mobile/` – Flutter app (Android + iPhone).

## Build the app
```
cd kavinesh_mobile
flutter create .          # generates android/ and ios/ folders (keeps lib/ and pubspec.yaml)
flutter pub get
flutter run               # test on a connected phone
flutter build apk --release     # Android APK  -> build/app/outputs/flutter-apk/app-release.apk
```
On Android add internet permission if missing: `<uses-permission android:name="android.permission.INTERNET"/>` in
`android/app/src/main/AndroidManifest.xml` (release builds need it). Use an https website address.

First launch: type your website address (e.g. `https://yourdomain.com/kavinesh_invoice`), username and password (same as website).

## Important
- db.php on the ONLINE server must have the online database host/user/password (not localhost/root).
- The API creates one extra table `api_tokens` (login sessions). No existing table is changed.

## Get the APK without installing anything (GitHub)
1. Create a free GitHub account and a new private repository.
2. Upload the contents of this folder (including the hidden `.github` folder) to the repository.
3. Open the repository's **Actions** tab, choose **Build Android APK**, click **Run workflow**.
4. After about 5-8 minutes open the finished run and download **kavinesh-apk** (contains `app-release.apk`).
5. Copy the APK to your phone, tap it, and allow "Install unknown apps" when asked.
