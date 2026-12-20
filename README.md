# Arthiq

Make your money meaningful. A private, offline-first money tracker for Android, built with Flutter by Dharma Web Services.

## What is inside

- **Money:** accounts, expense / income / transfer, categories, budgets, goals, planned payments, loans, multi-currency, reports and search.
- **Reason history:** pick a category and Arthiq suggests what you entered there before ("gobi, 50"). Tap one to fill the note (only the reason is suggested, not the amount).
- **Assets and live prices:** gold, silver, shares, deposits, property, vehicles and more, with gain or loss, a mix chart and net worth. Gold and silver (per gram) refresh by themselves from the internet about once a minute while the Assets screen is open, and assets with a symbol (`GOLD`, `SILVER`, or a ticker such as `RELIANCE.NS`) follow the live price. Prices are international market prices, not shop rates. Exchange rates for other currencies can be fetched with one tap.
- **Private vault:** separate private accounts and transactions in their own encrypted file. There is no button for it: tap the logo on Home five times. The vault PIN, fingerprint unlock and every vault setting live inside the vault. Vault entries never appear in totals, charts, search, CSV or JSON exports, or the widget. Google Drive backups and encrypted backup files carry the vault as its own encrypted file, and restoring it asks for the vault PIN. If the PIN is forgotten the vault cannot be opened. The welcome pages explain how to open and set it up, and nothing in the app mentions it afterwards.
- **SMS tracking: switched off in this version.** Google Play Protect blocks any app installed from a website or file manager if it asks for SMS access (India included), so the build you share from your own site has no SMS permission. The SMS code stays in the project and is hidden; see "SMS reading, for a Google Play build" below.
- **Five themes**, each in light and dark, following the phone by default: Emerald, Sapphire, Rosewood, Graphite, Saffron.
- **No swipe to delete.** Delete from inside an item, with a confirmation you can switch off.
- **Exchange rates:** More, Exchange rates is a converter you can open any time (22 currencies, live rates), plus the rates Arthiq uses for accounts in other currencies.
- **Google Drive backup (like WhatsApp):** Settings, Google Drive backup. Back up now, or automatic daily, weekly or monthly (Wi-Fi only by default). Backups go to a hidden app folder in your own Drive; the newest three are kept. The private vault travels inside it as the same encrypted file (it still needs the vault PIN).
- **Check for updates:** downloads the new version inside the app and opens Android's installer.
- **Privacy policy** is shown inside the app.
- App lock (fingerprint, face or phone PIN, lock right away or after a delay), encrypted backup, CSV / JSON export, CSV import (also reads Ivy Wallet exports), home-screen widget.
- **Goal jars:** every goal is a glass jar. One marble is one fortieth of the target, so a full jar means the goal is reached. Adding savings drops marbles in; withdrawing pops them out. Each jar keeps a history, and the closest goal also shows on Home.
- **Updates:** when Arthiq opens it checks for a newer version and offers it once ("Later" skips that version). A daily background check also posts a notification if the phone was offline or the app closed when the version was published. Android asks once to allow notifications.
- **Widgets:** the balance widget, Quick add (Expense, Income, Transfer buttons that open the Add screen on that type) and Budget progress. Quick add shows no numbers. Budget progress shows names and percentages; amounts appear only if you switch on "Amounts on home-screen widget" in Settings. The private vault never appears on a widget. Add them from your phone's widget picker after `python tools/setup_android.py` and a rebuild.
- **Languages:** English, हिन्दी, తెలుగు and ಕನ್ನಡ. Every screen switches, including dates and system dialogs. Translations are in `tools/i18n/part*.py`; run `python3 tools/i18n/build.py` after editing them.

## Build on your computer

You do **not** need Android Studio. You need:

1. **Flutter** (https://docs.flutter.dev/get-started/install/windows). It also needs the Android command-line tools; run `flutter doctor` and accept the Android licences with `flutter doctor --android-licenses`.
2. **A JDK** (version 17 or 21). `keytool` comes with it. `tools/make_keystore.py` finds it in the usual folders; if it cannot, run it with `--keytool "C:\Program Files\Java\jdk-21\bin\keytool.exe"`.
3. **Python 3.**

PowerShell (Windows):

```
flutter create . --org com.dws --project-name arthiq --platforms=android
Remove-Item test\widget_test.dart -Force
python tools\make_keystore.py
python tools\setup_android.py
Add-Content android\gradle.properties "`nkotlin.incremental=false"
flutter pub get
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

bash (macOS / Linux):

```
flutter create . --org com.dws --project-name arthiq --platforms=android
rm -f test/widget_test.dart
python3 tools/make_keystore.py
python3 tools/setup_android.py
flutter pub get
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

Install `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` on almost any recent phone.

- **SMS reading, for a Google Play build.** It is off by default: `lib/config.dart` has `kSmsEnabled` set to false, and `tools/setup_android.py` removes `READ_SMS` from the manifest. To switch it on for a Google Play release, set `ARTHIQ_SMS=1` for the setup step (PowerShell: `$env:ARTHIQ_SMS = "1"`), build with `flutter build appbundle --release --dart-define=ARTHIQ_SMS=true`, and complete Google Play's SMS permission declaration form first. Never publish that build on your own site: Play Protect will block it. The onboarding tracking page, the Tracking row in Settings and the account "last 4 digits" field come back with the flag. If SMS then will not turn on, open Settings, Tracking and tap "SMS not turning on?" for the three checks; on Android 13 and newer a file-installed app also needs App info, three dots, "Allow restricted settings".
- **Signing key.** `tools/make_keystore.py` creates it once. Back up `android/arthiq-release.jks` and its password. Without the same key, an update cannot install over the old app and the phone asks to uninstall first, which wipes the data. Never commit these files (they are git-ignored).
- **Versions.** Raise `version:` in `pubspec.yaml` for every release, for example `1.0.1+11`. The first stable release is `1.0.0+10`. The part before the `+` is the version people see and the update check compares; the number after it is the build number, which Android needs to go up on every build you install over another (`+10`, then `+11`, `+12`, and so on, never down). Small fixes: `1.0.1+11`. New features: `1.1.0+12`.
- **Moving from Aurum.** Arthiq uses the app id `com.dws.arthiq`, so it installs next to Aurum. In Aurum make an encrypted backup, then in Arthiq use Settings, Your data, Restore backup. Old `.aurum` and `.json` backups open.

## Admin console (installs, updates and publishing a new version)

`admin/` is a single web page (no build step) like the Lipi admin console: sign in, see installs and updates, and **upload the new APK so people can update from inside the app**. It runs free on Vercel with a free Supabase project.

**What the app reports.** Only twice: when it is first opened after setup (install) and when it is first opened after each new version (update). It sends a random install id, the app version, the Android version and phone model, the name and age typed during setup, and an approximate city looked up from the phone's internet address (the app never uses GPS). It never sends money, notes, vault data or messages. There is no switch for this in Settings. Because it collects a name, age and place, your privacy policy and Google Play's Data safety form must say so (the in-app policy and `admin/privacy.html` already do). It also does not report daily use, so there is no "active users" number.

**One-time setup (about 15 minutes):**

1. **Supabase.** Create a free project at supabase.com. Open *SQL Editor*, paste all of `admin/schema.sql` and run it. It is safe to run again later.
2. *Authentication, Users, Add user*: create your own login (email and password). Under *Authentication, Sign In / Providers, Email* turn **off** "Allow new users to sign up".
3. In the SQL editor run, with your email: `insert into public.admins (email) values ('you@example.com');`
4. *Project Settings, API*: copy the **Project URL** and the **anon / publishable** key. Never use or paste the `service_role` / secret key anywhere.
5. Put them in `admin/config.js`. Put the same two values in the app: either paste them into `_pasteSupabaseUrl` and `_pasteSupabaseKey` in `lib/config.dart`, or build with `--dart-define=ARTHIQ_SUPABASE_URL=... --dart-define=ARTHIQ_SUPABASE_KEY=...`.
6. **Vercel.** *Add New, Project*, import your repo (or drag the `admin` folder in), set **Root Directory** to `admin`, Framework Preset **Other**, no build command. Deploy and sign in. On a phone, use *Add to Home screen*.
7. Update the `connect-src` line in `admin/vercel.json` only if you do not use a `*.supabase.co` project address.

**Publishing an update (every release):**

1. Raise `version:` in `pubspec.yaml` (for example `1.0.1+11`) and build as usual, signed with **the same key as the installed app**.
2. In the admin page, *Publish update*: type the version (`1.0.1`, the part before the `+`), the notes, choose `app-arm64-v8a-release.apk` (and optionally `app-armeabi-v7a-release.apk` for very old phones), and press **Upload and publish**. The page checks the file's SHA-256 in your browser, uploads it to the `releases` storage bucket and publishes it. Supabase's free plan allows files up to 50 MB; an APK is about 22 MB.
3. In Arthiq, **Check for updates** now shows the notes and an **Update** button. The app downloads the file, checks it matches the published checksum, and opens Android's installer. The first time, Android asks to allow installs from Arthiq, and the person taps **Install** once. Android does not allow completely silent updates for apps installed outside Google Play.

An update only installs over the old app if both are signed with the same key. If it does not, Android shows "App not installed" and the person would have to uninstall first.

## Google Drive backup

Settings, **Google Drive backup**: *Back up now*, or choose daily, weekly or monthly. Automatic backups run when the app is opened (or comes back to the front) and a backup is due; they are not true background jobs. Files go to a hidden app folder in the person's own Drive (not their normal Drive files), and the newest three are kept. They are plain JSON, so anyone with access to that Google account's app data could read your accounts and entries; the private vault inside is still the encrypted file, protected only by your vault PIN (a 6-digit PIN could be guessed offline, so use up to 10 digits). Restore asks for the vault PIN when the backup holds a vault, and the fingerprint unlock must be turned on again afterwards. Restore replaces what is on the phone, after a confirmation and the app lock.

It needs a one-time Google Cloud setup, with **your signing key's SHA-1**:

1. **Get the SHA-1** (PowerShell, from the project folder; use the `keytool.exe` from your JDK, and the password you chose in `make_keystore.py`, also written in `android\arthiq-release.secrets.txt`):
   ```
   & "C:\Program Files\Java\jdk-21\bin\keytool.exe" -list -v -keystore android\arthiq-release.jks -alias arthiq
   ```
   Copy the **SHA1** line (not SHA256). For a debug build run with `flutter run`, get that key's SHA-1 too: `& "C:\Program Files\Java\jdk-21\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android`. If the app is later on Google Play with Play App Signing, add the SHA-1 from Play Console, Setup, App signing as well.
2. Go to https://console.cloud.google.com, create a project (for example "Arthiq").
3. *APIs & Services, Library*: find **Google Drive API** and press **Enable**.
4. *APIs & Services, OAuth consent screen* (Google Auth platform): choose **External**, app name "Arthiq", your support email. Under *Audience / Test users* add your own Google email (until you publish the consent screen, only test users can sign in; the `drive.appdata` permission Arthiq asks for is non-sensitive, so no Google verification review is needed). Under *Data access / Scopes* add `.../auth/drive.appdata`.
5. *Credentials, Create credentials, OAuth client ID*, twice:
   - Type **Android**: package name `com.dws.arthiq`, SHA-1 from step 1 (create one per SHA-1 if you have several).
   - Type **Web application** (no redirect needed): copy its **Client ID**. This is the one the app needs.
6. Paste the Web client ID into `_pasteGoogleClientId` in `lib/config.dart` (or build with `--dart-define=ARTHIQ_GOOGLE_CLIENT_ID=...`), rebuild, and install.
7. On the phone: Settings, Google Drive backup, **Back up now**, choose your Google account, allow. Then try **Restore**.

If it says Drive is "not set up" or sign-in is not available: the package name, SHA-1 or Web client ID does not match the key the installed APK was signed with. A build signed with a different key (for example the debug key) needs its own Android OAuth client.

## Honest limits

- This code has not been compiled or run on a phone yet. Run `flutter analyze` and `flutter test` first and fix anything they report.
- Live prices come from free public sources (xaus.com for gold and silver, open.er-api.com for exchange rates, Yahoo Finance for tickers). They are indicative, can lag or stop working, and need internet; manual values always work.
- The vault uses a PIN of 6 to 10 digits. A short PIN is weaker than a long password against someone who copies the file, so use all 10 digits if the contents matter.
- SMS reading (off in this version) is Android only and scans when the app opens.
- Not yet proven on a real phone or live service: the in-app update download and install, Google Drive backup, the install/update reporting and the admin page against a real Supabase project (the admin page was smoke-tested against a fake one).
- A Drive backup is plain JSON and automatic backups depend on the app being opened; the location in the admin page comes from the phone's internet address, so it can be the carrier's city.
- The Hindi, Telugu and Kannada texts were written by an AI and should be read by a native speaker before release. Names you type (accounts, notes, merchants) are shown as typed. The phone's own fingerprint prompt follows the phone's language, not the app's.
- Telugu and Kannada letters come from the phone's own fonts.

## Credits

Arthiq is original code. Its CSV import can read the export format of Ivy Wallet.
