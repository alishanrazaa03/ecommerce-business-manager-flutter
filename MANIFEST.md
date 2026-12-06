# Ecom Audit — APK snapshot manifest

Push-ready snapshot of the Ecom Audit Flutter app (v1.0.0).
Staged because the target repo does not exist yet and this agent cannot
create GitHub repos or push.

## Target repo

`alishanrazaa03/ecommerce-business-manager-flutter` (to be created by the parent)

## What is in this snapshot

Text files only (41 files, ~396 KB):

- `lib/` — full app source (main, models, store, theme, widgets, 10 screens)
- `test/` — `app_test.dart` (10 tests: profit math, duplicate TX refusal,
  CSV import, widget flows)
- `android/` — Android project (applicationId `com.ecomaudit.ecom_audit`,
  label "Ecom Audit"). **Binary template files excluded on purpose:**
  `android/gradle/wrapper/gradle-wrapper.jar` and the 5
  `android/app/src/main/res/mipmap-*/ic_launcher.png` files are restored by
  the workflow (same pattern as the proven `flutter-toolchain-test`).
- `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.gitignore`
- `.github/workflows/build-apk.yml` — builds the release APK on push /
  manual dispatch (JDK 17, Flutter 3.50.2), runs `flutter analyze` +
  `flutter test` first, uploads `app-release.apk` as an artifact and
  publishes GitHub Release `v1.0.0`.

## Verified before staging

- `flutter analyze` — **No issues found!**
- `flutter test` — **10/10 passed**
- `flutter build web --release` — succeeds (see `build/web` in the project)
- A copy of this exact snapshot (with the workflow's binary-restore steps
  run by hand) passes `flutter analyze` with no issues.

## Push command (run once the repo exists)

```bash
cd ~/workspace/ecommerce-business-manager/flutter-app/gh-snapshot
git init -b main
git add .
git commit -m "Ecom Audit v1.0.0 — Flutter app (dashboard, orders, shipments, products, profit, couriers, payments, reports, settings)"
git remote add origin https://github.com/alishanrazaa03/ecommerce-business-manager-flutter.git
git push -u origin main
```

The GitHub Actions workflow then builds the release APK automatically.
Download it from the workflow run's artifacts, or from the `v1.0.0`
release it publishes.

## APK status

**Blocked on repo creation** — local `flutter build apk` is blocked in this
sandbox (Gradle daemon loopback connection fails: Broken pipe /
DaemonConnectionException); the APK will be built by GitHub Actions once
the repo above exists and the snapshot is pushed.
