# Kavinesh Polymers – Mobile App (Phase 3: Sales + Receive Money + Reports)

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


## What is in Phase 2 (Sales)
- Sales Invoice: create and amend (SGST+CGST or IGST, product picker from master, sales account), delete.
- Posting to Sales / Output GST / Accounts Receivable (1-1004) exactly like the website (same posting log table).
- Sales Collection: pending invoices, receive payment (deposit account, mode, reference), receipts list, delete receipt.
- Update `api/` on the server (new file `api/sales.php` + updated `api/index.php`) BEFORE installing the new app.
- Safety difference vs website: the app will not delete an invoice that still has receipts; delete the receipts first.


## What is in Phase 3
- Receive Money: customer receipt and other income / capital entries, list, delete (balances reversed). Same postings as receive_money.php.
- Sales Report: filters All / Month / Date Between / Product / Customer, tax allocated per line, totals.
- Customer Ledger: financial-year or monthly ledger with opening balance, receipts and running Dr/Cr balance.
- Invoice PDF: Print / Share button on the invoice screen (tax invoice with amount in words).
- Server: upload `api/index.php`, `api/sales.php` and the NEW `api/phase3.php`.
