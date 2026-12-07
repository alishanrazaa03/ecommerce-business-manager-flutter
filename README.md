# Ecom Audit

E-Commerce Business Manager — Courier Management, COD Reconciliation &
Profit Audit System. A free, offline-first Flutter app for Pakistani
e-commerce sellers. Installs as a direct APK (no Play Store).

## What it does

- **Dashboard** — 13 stat cards, date + courier filters, profit-over-time
  chart, courier performance, in-app alerts.
- **Orders** — add/edit/search, cost snapshot per order (later product price
  changes never rewrite old orders).
- **Shipments** — parcels with status filters (incl. stuck > 7 days), manual parcel/report CSV upload (existing CNs updated), bulk CN paste,
  courier sync, CSV export.
- **Products** — cost = purchase + packing + other; cost history preserved.
- **Profit** — calculator (selling price − all costs = net profit + margin),
  per-order profit/loss, product-wise and courier-wise summaries, ad-expense
  entry with ROAS.
- **Account** — local sign-up/login with hashed password, persistent
  session, logout and change-password. No cloud account.
- **Couriers** — TCS, PostEx, Leopards, M&P, Trax, Call Courier,
  Pakistan Post, Other. Credentials stored on-device only. Live Test
  Connection, manual Sync Now, Sync All and 30-minute auto-sync while the
  app is open. PostEx, Leopards and M&P import account parcels; TCS can
  import with eCom credentials. Sync fetches status/history, delivered and
  returned state, COD, charges, tax and payment/settlement details where
  the courier API provides them.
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
flutter test           # 18 tests
flutter build web --release   # preview in build/web
```

Local `flutter build apk` is blocked in this sandbox (Gradle daemon
loopback failure); the release APK is built by GitHub Actions — see
`gh-snapshot/MANIFEST.md` for the push command once the repo
`alishanrazaa03/ecommerce-business-manager-flutter` exists.

## Tech

Flutter 3.50.2 / Dart 3.14.2, Material 3, `fl_chart`, `shared_preferences`,
`file_picker`, `intl`, `http`, `crypto`. No backend or paid packages.


## Supabase cloud account (email OTP)

Build with your Supabase project values:

```bash
flutter build apk --release   --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co   --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
```

Before the first cloud login:

1. Run `supabase_setup.sql` once in the Supabase SQL Editor.
2. In Supabase Authentication email templates, make the Magic Link / OTP template show the numeric code with `{{ .Token }}` (otherwise Supabase sends a magic link instead of a code).
3. Keep Row Level Security enabled. The app uploads business data only to the signed-in seller's own row; courier credentials stay on the device.
