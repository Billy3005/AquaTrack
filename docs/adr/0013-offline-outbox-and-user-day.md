# ADR-0013: Reliable Drink Logging Outbox, User-Timezone Days, and Resilient Sessions

- Status: Accepted
- Date: 2026-12-24

## Context

Three reliability bugs affected live Wafubi users across logging, day rollovers, and authentication:

1. **Lost or miscounted drinks in `home_provider.dart`.**
   - *Timeout guessing dropped drinks:* when Drink A (250 ml) timed out without reaching the server and Drink B (250 ml) succeeded, retrying A matched B's row by `(volume, liquid_type, source, ±5 min)` and discarded A—leaving one row on the server instead of two.
   - *Mutable total rollback corrupted totals:* running `refresh()` while a drink was in flight replaced the total with the server's total (which did not yet include the in-flight drink); when the request then failed, the rollback subtracted 250 ml from a total that never included it (showing 750 ml when the server had 1,000 ml).
   - Quick log, Log Drink, Smart Scan, and Coach did not share a durable client queue, and `refresh()` set `AsyncValue.loading()`, flashing the Home skeleton on every app resume.
   - `_showXpGain` fired immediately on tap rather than after server confirmation with the actual `xp_earned` (which is 0 once the 200 XP daily cap is reached).

2. **Server-local calendar days instead of the user's day.**
   - Intake queries, `DailySummary`, streaks, stats, levels, coach, analytics, and leaderboard relied on server `date.today()` / `datetime.now()` (UTC in production), causing late-night Vietnam drinks (00:00–06:59 UTC+7) to land on the wrong day.
   - `DELETE` and `PUT /intake/{id}` did not recompute `DailySummary`, `PUT` applied an obsolete `max(1, volume // 100)` XP rule and crashed with 500 on explicit `null` fields, and `POST /intake/` capped volume at 2,000 ml while Smart Scan estimated up to 5,000 ml.

3. **Surprise logouts on transient network errors.**
   - `ApiClientImpl._doRefresh()` cleared stored tokens on *any* exception (offline, timeout, 5xx), and `AuthRepositoryImpl.refreshToken()` logged the user out on transient refresh errors.
   - `POST /auth/refresh` did not rotate the refresh token, and refresh tokens expired after 7 days.

## Decision

### 1. Idempotent Backend Logging & Offline Timestamps
- `POST /api/v1/intake/` accepts optional `client_log_id` (8–64 chars, `[A-Za-z0-9_-]`) and optional timezone-aware `logged_at` (at most as old as a refresh token lives, 30 days; naive values rejected with 422; a time ahead of the server's, from a phone clock running fast, is stored as the server's time).
- `intake_logs` adds nullable `client_log_id` and a unique index `uq_intake_logs_user_client_log_id` on `(user_id, client_log_id)` (allowing unlimited `NULL` rows for app 1.0.2 compatibility). Added via idempotent startup migration `_ensure_intake_log_columns()` in `app/core/database.py` safe on Postgres and SQLite.
- Duplicate `(user_id, client_log_id)`—including concurrent races catching `IntegrityError`—returns the existing row with HTTP 201 and re-runs no side effects (no duplicate XP, coins, summary, streak, or referral credit).
- Raised volume cap to 5,000 ml in intake schemas and `mcp_server/server.py`. Removed `POST /api/v1/intake/debug`.

### 2. Single User-Timezone Day Helper & Summary Recompute
- Created `aquatrack_backend/app/core/time_utils.py` (default `Asia/Ho_Chi_Minh`, invalid IANA names fall back safely) and reused it across intake, daily summary, quests, streaks, stats, levels, coach, analytics, friends, and leaderboard.
- All timestamps are stored as UTC instants; helpers normalize both Postgres `timestamptz` and SQLite naive UTC timestamps without rewriting historical rows.
- `DELETE /intake/{id}` and `PUT /intake/{id}` recompute that local day's `DailySummary` (volumes, count, XP, goal reached) and resync streak. `PUT` preserves the flat create XP rule and rejects explicit `null` for `volume_ml` or `liquid_type` with 422.
- **Anti-farming & already-paid coins:** Deleting a log removes its `xp_earned` from authoritative XP (`sum(IntakeLog.xp_earned + bonus_xp) + user.total_xp`), and re-logging is still capped at 200 XP per local day. Coins already paid on level-up are **kept (never clawed back)** because `reconcile_level_coins` uses the monotonic high-water mark `user.coins_granted_up_to_level` (ADR-0008), so crossing the same level again awards 0 coins.

### 3. Sliding 30-Day Refresh Tokens & Resilient Client Refresh
- `REFRESH_TOKEN_EXPIRE_DAYS` raised to 30; `POST /auth/refresh` returns a newly issued `refresh_token` alongside `access_token` (ignored safely by app 1.0.2) while preserving the active-user check.
- `ApiClientImpl._doRefresh()` clears tokens **only** when `/auth/refresh` responds with HTTP 401 or 403; network errors, timeouts, and 5xx preserve the session. Rotated `refresh_token` is saved when present.
- `NetworkClient` skips auto-refresh on public endpoints (preventing `/auth/refresh` self-deadlock), marks retried requests to prevent loops, and reuses a freshly rotated token when parallel 401s arrive staggered after the single-flight refresh completes.

### 4. Persistent User-Scoped Outbox & Single Source of Truth (Flutter)
- Every drink entry point (Home quick log, Log Drink screen, Smart Scan, Coach quick reply) routes through `HomeNotifier.logDrink`, generating a UUID v4 `client_log_id` and persisting an `OutboxDrinkItem` to Hive box `intake_outbox` (keyed `userId:clientLogId`) **before** any HTTP call.
- A single-flight FIFO sender drains oldest-first on: new item, app resumed, `connectivity_plus` reconnect, pull-to-refresh, `"Thử lại"`, and sign-in, with exponential backoff on transient failures (network, timeout, 5xx, 429). On 401, items pause with `waitingForSignIn = true` until sign-in. On other 4xx, items stop retrying (`refused`), stop counting toward the water total, and offer `"Xoá"`.
- **One source of truth (`computeDisplayedSummary`):**
  `displayedTotal = confirmedTodayTotal + locallyConfirmedTodayNotYetInSnapshot + todayNonRefusedOutboxNotYetConfirmed`.
  To prevent double-counting between `POST /intake/` confirmation and summary reload, the confirmed item moves into `_locallyConfirmedToday` (keyed by `client_log_id`) when removed from the outbox, and `_fetchConfirmedSnapshotFromServer` captures `includedClientLogIds` and `includedServerLogIds` alongside `totalEffectiveMl` (re-reading once if log count and summary count diverge) before pruning `_locallyConfirmedToday`.
- **Confirmed-only cache (`confirmed_daily_summary`):** Stores only confirmed server totals keyed by `userId:YYYY-MM-DD`, rejecting any entry whose `dateKey != today` so yesterday's cache is never shown as today.
- **No flash & honest XP:** `refresh()` never emits `AsyncValue.loading()` once data is shown. XP celebration fires only on `lastConfirmedXpEventProvider` when server-confirmed `xp_earned > 0`.
- **Account isolation:** Sign-out never clears `intake_outbox`; each user loads and drains only keys matching their own `userId`.

## Consequences

**Positive**
- Eliminates both reproduced logging bugs: drinks are neither silently merged into another row nor subtracted below the server total, and restarts mid-request never duplicate rows.
- Vietnam late-night drinks (00:00–06:59 UTC+7) land on the user's actual calendar day across all endpoints.
- Offline startup, midnight rollovers, account switching, and transient network outages during token refresh behave predictably without losing drinks or kicking users to login.
- Full backwards compatibility with live app 1.0.2 clients.

**Negative / Trade-offs**
- Two Hive boxes (`intake_outbox` and `confirmed_daily_summary`) now coexist alongside the legacy `HiveStorageService` boxes used by other screens; consolidating legacy storage is left for a future cleanup.
- The backend `User` model does not yet store a `password_changed_at` timestamp, so refresh tokens cannot yet be invalidated by password reset until that column is added.
- `WaterlineHero` (owned by the UI redesign stream) hardcodes the `+20 XP` pill label when `showXpGain` is true; non-20 positive server XP values fall back to a snackbar while 0 XP suppresses celebration cleanly.

## Revisit when

- A `password_changed_at` column is added to `users`, so `/auth/refresh` and access-token verification reject tokens issued before a password reset.
- App 1.0.2 is retired and `client_log_id` can become required on `POST /intake/`.
- `WaterlineHero` accepts an explicit `xpAmount` prop so any positive server XP renders directly in the hero badge.
