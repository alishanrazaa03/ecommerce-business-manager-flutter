# Ecom Audit

E-Commerce Business Manager — Courier Management, COD Reconciliation &
Profit Audit System. A free, offline-first Flutter app for Pakistani
e-commerce sellers. Installs as a direct APK (no Play Store).

## What it does

- **Dashboard** — 13 stat cards, date + courier filters, profit-over-time
  chart, courier performance, in-app alerts.
- **Orders** — add/edit/search, cost snapshot per order (later product price
  changes never rewrite old orders).
- **Shipments** — parcels with status filters (incl. stuck > 7 days), CSV
  import (duplicate CNs skipped, statuses normalized), CSV export.
- **Products** — cost = purchase + packing + other; cost history preserved.
- **Profit** — calculator (selling price − all costs = net profit + margin),
  per-order profit/loss, product-wise and courier-wise summaries, ad-expense
  entry with ROAS.
- **Couriers** — TCS, PostEx, Leopards, M&P, Trax, Call Courier,
  Pakistan Post, Other. Credentials stored on-device only; local Test
  Connection (TCS Client ID validation). Live API sync is Phase 2.
- **Payments & COD Audit** — payment records (duplicate Transaction IDs
  refused), bank accounts, per-courier Expected vs Received vs Outstanding,
  delivered-but-not-settled list, settlement CSV import, manual adjustments
  with mandatory reason, full audit trail. Delivered never means paid.
- **Reports** — 10 reports (Daily/Monthly Sales, Delivered vs Returned,
  Product-wise Profit, Courier Performance, Outstanding Payments, COD
  Reconciliation, Business P&L, Ad Performance, Courier Charges Analysis)
  with CSV export.
- **Settings** — business info, currency (PKR default), default packing
  cost, per-courier rates, notification preferences, dark/light theme,
  JSON/CSV data export, clear-all-data.

Data is stored locally on the device (SharedPreferences JSON) — works
offline on Android and in the web preview, and persists across reloads.

## Run it

```bash
export PATH="$HOME/flutter/bin:$PATH"
flutter pub get
flutter analyze        # 0 issues
flutter test           # 10 tests
flutter build web --release   # preview in build/web
```

Local `flutter build apk` is blocked in this sandbox (Gradle daemon
loopback failure); the release APK is built by GitHub Actions — see
`gh-snapshot/MANIFEST.md` for the push command once the repo
`alishanrazaa03/ecommerce-business-manager-flutter` exists.

## Tech

Flutter 3.50.2 / Dart 3.14.2, Material 3, `fl_chart`, `shared_preferences`,
`file_picker`, `intl`. No backend, no accounts, no paid packages.
