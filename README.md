# Kavinesh Polymers – Mobile App (FINAL)

## Server files (inside your website's `api` folder, next to `db.php` one level up)
`index.php`, `sales.php`, `phase3.php`, `web_login.php`, `.htaccess`
Test: https://YOUR-DOMAIN/kavinesh_invoice/api/index.php?r=ping  ->  {"ok":true,...}

## Native screens (built in the app)
Login, Dashboard, Product / Customer / Supplier / Unit / User / GST masters, Sales Invoice (create, amend, delete, PDF),
Invoice History, Sales Collection (pending, receive, receipts), Receive Money, Sales Report, Customer Ledger.

## Website pages opened inside the app (auto sign-in, same database, 100% same results)
Purchase Entry, Purchase History, Spend Money, Purchase Report, Journal Entry, Ledger Account, Trial Balance,
Profit & Loss, Balance Sheet, Bank Reconciliation, GST Report, Accounts Master (edit), Company Profile (edit),
Combined / Edit Receipts.
These use `api/web_login.php` (one-time 2-minute sign-in ticket). Only the whitelisted pages inside that file can be opened.

## Build the APK (GitHub)
Upload the folder contents to your repository, open Actions -> Build Android APK, download `kavinesh-apk`.
