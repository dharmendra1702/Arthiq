/// Studio and app constants. Edit here, not in the screens.
const kAppName = 'Arthiq';
const kTagline = 'Make your money meaningful.';

const kWebsiteUrl = 'https://www.dharmawebservice.in/';
const kAppsUrl = 'https://www.dharmawebservice.in/applications';
const kPrivacyUrl = 'https://www.dharmawebservice.in/privacy';
const kSupportEmail = 'dharmawebservice@gmail.com';

/// Your Supabase project (Project Settings, API). The URL and the publishable
/// (anon) key are meant to be public: the database rules only let the app
/// report an install and read the latest release. NEVER put the service_role
/// (secret) key here. Paste them between the quotes below, or pass them when
/// building:
///   --dart-define=ARTHIQ_SUPABASE_URL=https://xxxx.supabase.co
///   --dart-define=ARTHIQ_SUPABASE_KEY=sb_publishable_...
/// With either one empty, the app never contacts your server.
const _pasteSupabaseUrl = 'https://kxpjakatjnhyagfiskld.supabase.co';
const _pasteSupabaseKey = 'sb_publishable__pjktFo0MTjUxee4GnU23g_SuSuWuc_'; // publishable key: safe in the app by design
const _envUrl = String.fromEnvironment('ARTHIQ_SUPABASE_URL');
const _envKey = String.fromEnvironment('ARTHIQ_SUPABASE_KEY');
const kSupabaseUrl = _envUrl != '' ? _envUrl : _pasteSupabaseUrl;
const kSupabaseKey = _envKey != '' ? _envKey : _pasteSupabaseKey;
const kCloudOn = kSupabaseUrl != '' && kSupabaseKey != '';

/// The "Web application" OAuth client ID from Google Cloud (it is not a
/// secret). Google Drive backup needs it. Paste it below or pass
/// --dart-define=ARTHIQ_GOOGLE_CLIENT_ID=... See README, "Google Drive backup".
const _pasteGoogleClientId = '668472635484-0lm3v9dl6cnr8408vb3qbasedilk9p6s.apps.googleusercontent.com'; // e.g. '1234-abc.apps.googleusercontent.com'
const _envGoogle = String.fromEnvironment('ARTHIQ_GOOGLE_CLIENT_ID');
const kGoogleServerClientId = _envGoogle != '' ? _envGoogle : _pasteGoogleClientId;

/// SMS reading is switched OFF. Google Play Protect blocks any app installed
/// from a website or file manager if it asks for SMS access (India included),
/// so the build you share from your own site must not have it. The code stays
/// in the project for a Google Play release, where it can be switched on:
///   ARTHIQ_SMS=1 python tools/setup_android.py
///   flutter build appbundle --release --dart-define=ARTHIQ_SMS=true
const kSmsEnabled = bool.fromEnvironment('ARTHIQ_SMS', defaultValue: false);
