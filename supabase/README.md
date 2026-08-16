# Supabase — Phase 1 foundation

## Applying the schema

**Option A — Dashboard (fastest, no CLI setup):**
1. Open your project on supabase.com → SQL Editor.
2. Paste and run `migrations/0001_init_schema.sql` first.
3. Then paste and run `migrations/0002_row_level_security.sql`.

**Option B — Supabase CLI** (better once you have more than a couple migrations):
```
supabase login
supabase link --project-ref <your-project-ref>
supabase db push
```

## Running the app with Supabase configured

Credentials are passed at build/run time, never hardcoded:

```
flutter run \
  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-anon-key
```

In Android Studio: Run → Edit Configurations → your `main.dart` config →
"Additional run args" → add the two `--dart-define` flags there so you don't
have to type them every run.

Running the app **without** these set still works exactly as before —
`SupabaseBootstrap.init()` is a no-op in that case, and nothing else in this
phase touches Supabase yet. See `lib/core/supabase/supabase_bootstrap.dart`.

## What's NOT done in this phase

- No screen reads/writes to Supabase yet — this is foundation only (schema +
  client bootstrap).
- No Auth wiring (Phase 2).
- No sync outbox (Phase 3) — that hangs off the `BillingRepository` /
  `CustomerRepository` / `InventoryRepository` classes added in Phase 0.
- `shops`/`organizations` rows are not created anywhere by the app yet —
  that's part of Phase 2 (mapping the existing onboarding flow to create an
  `organizations` + `shops` row, carrying over `business_type` →
  `shop_type`).
