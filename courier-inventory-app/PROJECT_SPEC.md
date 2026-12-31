# Courier Inventory App — Project Spec

New simple Flutter Android app, separate from Ecom Audit. Built 31 Dec 2026 per Ali's requirements.
Code: `app/` (package `courier_inventory`, Android ID `com.courierinventory.courier_inventory`).
UI: black/white/orange, Roman English labels. Local storage only (SharedPreferences JSON),
no login, no server, no personal data hardcoded, starts empty. NO amounts/COD anywhere — counts only.

## Features (v1)
- Dashboard opens first: TOTAL card + TCS, Leopards, PostEx, Other cards.
  Each card: Aaj Diye (given today), Aaj Returns (returned today), Pending (total), Delivered (total).
- Scanner (mobile_scanner, barcode + QR, torch button):
  - "Scan Karo — Parcel Courier Ko Diya": scan parcel, app guesses courier, user confirms/changes, saved as Pending with today's date.
  - "Return Scan": scan returned parcel, marked Returned (added if new).
  - "Delivered Scan": scan parcel, marked Delivered (added if new).
  - Duplicate scan of existing parcel updates its status instead of duplicating.
- Manual entry: "Number Khud Likho" for damaged barcodes.
- Parcel list: all or per courier (tap card), filter Sab/Pending/Delivered/Returned,
  tap parcel to change status or delete.
- Aaj ki Loadsheet: today's given parcels grouped by courier with counts, copy to clipboard
  (consignment numbers only, no amounts).

## Courier detection rules (heuristic, user always confirms)
Applied to scanned value, uppercased, spaces/dashes removed:
1. Contains `TCS` -> TCS
2. Contains `POSTEX` or starts `PX` -> PostEx
3. Contains `LEOPARD`, starts `LCS` or `LEO` -> Leopards
4. 10–14 digit numeric -> TCS (TCS CN numbers are long numeric)
5. 2–4 letters + 6+ digits -> Leopards (common Leopards CN shape)
6. Otherwise -> Other

Limits, honestly: courier barcode formats are not officially documented for this use and
overlap (e.g. PostEx labels may be plain numeric and be guessed as TCS). Detection is a
guess to save taps; the confirm dialog always lets Ali change courier before saving.
Real label samples from each courier should be tested and rules tuned from them.

## Status updates — honest limit
Live courier tracking API fetch is NOT proven and NOT included in v1. Delivered/Returned/
Pending changes are manual: scan again in Return/Delivered mode, or tap in list.
No courier credentials are stored anywhere.

## Build
- `flutter analyze` and `flutter test` run locally (see report).
- APK: local Gradle builds have failed on this VM before (Ecom Audit pattern: GitHub Actions).
  This app has no GitHub repo yet; creating one + workflow is the next step before an
  installable APK can be delivered. Do not claim an APK exists until a build succeeds.

## Update 31 Dec 2026 (Ali clarification)
- Date filters on dashboard: Aaj / Is Hafta / Is Mahina / Sab Time.
  Diye Gaye, Returns, Delivered counted inside selected range; Pending always current total.
- Roz Ka Hisab (calendar icon): per-day breakdown, e.g. 1 Jan, 2 Jan — per courier
  Diye / Returns / Delivered counts for that date.
- Flow: scan on handover = given count for that courier+date; scan on return = returns;
  manual Delivered mark via Delivered Scan or tapping parcel in list (always works).
- Loadsheet: today's given parcels grouped by courier, copyable text, counts only.

## Tracking API integration layer (lib/tracking.dart)
Settings screen (gear icon): Ali enters keys in-app only, stored on-device, never hardcoded.
Sync button (top bar) checks all Pending parcels and auto-marks Delivered/Returned if the
courier response says so. Manual marking always remains as fallback.
- TCS: GET api.tcscourier.com/production/track/v1/shipments/detail?consignmentNo=...
  with X-IBM-Client-Id header. Subscription approval was unconfirmed (Dec 2026);
  integration is UNPROVEN until Ali's approved Client ID is tested live.
- Leopards: POST merchantapi.leopardscourier.com/api/trackBookedPacket/format/json/
  with api_key + api_password + track_numbers (merchant credentials needed).
  Endpoint shape from public merchant docs; UNPROVEN with Ali's account.
- PostEx: GET api.postex.pk/services/integration/api/order/v1/track-order/{cn}
  with token header (merchant token needed). UNPROVEN with Ali's account.
- Status parsing is keyword-based (delivered / returned / RTS) over the response;
  must be verified against real responses and tuned. Errors are counted and reported
  in-app, parcels stay Pending, nothing is guessed into Delivered on failure.
