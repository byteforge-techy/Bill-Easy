# BillEasy

Offline-first **GST billing & inventory** app for Indian kirana (grocery) shops.
Built with Flutter + Material 3. Sold door-to-door with a free 58mm Bluetooth
thermal printer.

- **Package:** `bill_easy` · **Brand:** `#185FA5` (blue) + `#D79A22` (brass)
- **Languages:** English · हिन्दी · ગુજરાતી (manual l10n, `context.tr('key')`)
- **Prices are GST-inclusive.** Tax docs (PDF / thermal receipts) stay English.

## What it does

- Barcode / weight billing, GST invoices (CGST/SGST, HSN), discounts
- Udhaar (credit) ledger per customer with FIFO payment allocation,
  WhatsApp reminders, and a reconciling account statement PDF
- UPI QR collection, cash/UPI/udhaar payment modes
- 58mm Bluetooth ESC/POS thermal printing + share bill as PDF/WhatsApp
- Daily sales/profit dashboard, expenses, Excel import of products & customers
- Works fully offline (sqflite). Local MPIN auth (salted PBKDF2 hash).

## Architecture

```
lib/
  core/
    database/        db_helper.dart  (sqflite, 7 tables + app_counters)
    repositories/    billing_repository, customer_repository, ledger.dart,
                     inventory_repository, auth_repository
    license/         Option A offline signed-code activation (Ed25519)
    security/        mpin_service.dart  (salted PBKDF2 hash)
    printing/        thermal_printer_service.dart (ESC/POS)
    l10n/            app_localizations.dart (en/hi/gu)
  features/          billing, customers, inventory, reports, dashboard,
                     expenses, settings, onboarding
  routes/            app_router.dart (go_router + ShellRoute)
```

**Ledger invariant:** `customers.total_due` is *derived*, never incremented
blindly. After any mutation it is recomputed from the `payments` ledger as
`Σ(credit) − Σ(payment)` (see `core/repositories/ledger.dart`). A negative
value means the customer is in credit (advance). All bill create/edit/delete
and payment flows run inside a single `db.transaction()`.

## Build

This app reads secrets at build time via `--dart-define` — they are **not**
committed. For a release build:

```bash
flutter pub get
flutter build apk --release \
  --dart-define=BILLEASY_UPI_ID=yourvpa@okaxis \
  --dart-define=BILLEASY_PAYEE_NAME=BillEasy
  # (optional, Phase 2 cloud auth)
  # --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

Keep a local `build.sh` with that command — it is gitignored.

### License activation (Option A)

Real activation uses offline **Ed25519 signed codes** bound to each install:

1. Open the owner-only code generator (kept off the repo and off interns'
   phones) and copy its **public key**.
2. Paste it into `kActivationPublicKeyB64` in
   `lib/core/license/license_codes.dart`, then build the APK (one build serves
   every shop — each install generates its own Install ID at runtime).
3. In the field: read the shop's Install ID → confirm payment → generate a
   code → paste it into the app. `license_service.check()` re-verifies the
   signed code on every launch, so the paid-until date can't be edited on a
   rooted phone.

## Status

Pre-launch pilot. Cloud sync (Supabase) and automated subscription renewals
(Razorpay/Cashfree UPI AutoPay) are planned post-pilot; the app is fully
functional offline without them.
