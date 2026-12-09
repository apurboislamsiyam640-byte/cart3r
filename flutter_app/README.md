# CART3R — Flutter App

CART3R (Data Entry & Earning) Android client, built with Flutter / Dart.
Design: Dark Navy + Electric Blue / Purple neon, glassmorphism cards,
Crown + "C" logo (drawn with widgets — no image asset needed).
UI language: Bengali, with a simple English toggle in Settings (placeholder
level: navigation/headers switch, full localisation is future work).

## What is implemented

- Splash / Get Started, Login (Gmail **or** WhatsApp number + password),
  Register (name, WhatsApp number, Gmail, password, optional referral code —
  **no OTP**). Session token is stored with `flutter_secure_storage`, so
  login persists across restarts (auto-login) until logout.
- Home dashboard: animated balance card with the **৳50 Welcome Bonus shown
  clearly** (also broken out on the Wallet screen), Data Entry entry point,
  today's progress, Daily Bonus claim, invite banner.
- **Coming Soon categories** (Survey, Video, App Install, Image Tagging):
  animated cards with pulsing neon glow and a shimmering
  "শীঘ্রই আসছে • Coming Soon" badge; tapping one opens an animated dialog
  saying the category is not live yet. **Data Entry is the only live
  category.**
- Tasks list + Task Details: Start opens the admin-provided Google
  Sheets/Forms URL (`url_launcher`), optional proof file via the system file
  picker, Submit sends the submission for admin approval. Rewards are
  per-task values from the server — nothing is hardcoded.
- Wallet: total / available / pending balances, welcome / task / referral
  breakdown, total withdrawn, filterable transaction history.
- Withdraw: bKash / Nagad / Rocket, account number, amount — minimum is the
  server setting (default **৳200**). Requests start as Pending.
- Profile, Invite & Earn (referral code copy, system share sheet, stats;
  referral bonus **৳20** to the owner, credited server-side).
- Notifications inbox (in-app; announcements are sent from the Admin Panel).
- Settings: language toggle, change password, Permission Manager, and the
  locked **Admin Panel** entry.
- Permission Manager: Notification, Camera and File explained in big, clear
  Bengali before anything is requested; Location is shown as
  **Not Required**. Permissions in the manifest are only `INTERNET`,
  `POST_NOTIFICATIONS` and `CAMERA`. There is **no SMS permission and no
  SMS reading/forwarding anywhere in this app**, no location, no
  accessibility, no Device Admin.
- Admin Panel (after a server-side gate: account role must be admin **and**
  the admin password must verify on the server — nothing is hardcoded):
  stats, user list with Ban/Restore, withdrawal Pending → Approve (Paid) /
  Reject, Data Entry task creation with a Sheets/Forms link, announcement
  sending, and Telegram settings. The Telegram bot token + chat id entered
  there are **POSTed to the server only** and are never stored in the app.

## Configuration

`lib/config.dart` — set the backend base URL (custom Node.js + PostgreSQL
server, **no Firebase**):

```bash
flutter run --dart-define=CART3R_API_BASE_URL=https://your-server.example.com
```

or edit the `defaultValue` of `AppConfig.apiBaseUrl`. No secrets belong in
the app: no Telegram token, no admin password, no API keys.

Expected backend endpoints are listed in the doc comment of
`lib/services/api_service.dart` (`/auth/*`, `/tasks/*`, `/wallet/*`,
`/withdrawals/*`, `/notifications`, `/referrals/me`, `/settings`,
`/admin/*`). All money (welcome bonus, rewards, referral bonus, withdrawal
decisions) is calculated and stored on the server; the app only displays it.

## Running

Requires the **Flutter SDK** (this source was written without an SDK on the
build machine, so it has not been compiled here):

```bash
cd flutter_app
flutter pub get
flutter run            # debug on a device/emulator
flutter build apk --release   # release APK (add your signing config first,
                              # see android/app/build.gradle TODO)
```

## Project layout

```
lib/
  main.dart                 app entry, providers, session restore routing
  config.dart               API base URL + business defaults (display only)
  theme/app_theme.dart      colours, gradients, theme, taka formatting
  l10n/app_strings.dart     BN/EN LanguageController (placeholder EN)
  models/                   user, task, wallet, withdrawal, notification…
  services/
    api_service.dart        REST client for the custom backend
    auth_provider.dart      session state + secure token storage
  widgets/
    common_widgets.dart     gradient scaffold, glass card, logo, buttons
    coming_soon_card.dart   animated Coming Soon card + shimmer badge
  screens/                  splash, login, register, home, tasks, task
                            details, wallet, withdraw, profile, invite,
                            notifications, settings, permission manager
  admin/                    admin gate, panel, users, withdrawals,
                            task create, telegram settings
android/                    manifest (minimal permissions), gradle, MainActivity
```
