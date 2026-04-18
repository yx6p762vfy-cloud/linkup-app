// lib/config/app_config.dart
//
// Les clés sont injectées au moment du build via --dart-define
// Exemple de lancement :
//   flutter run \
//     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
//     --dart-define=SUPABASE_ANON_KEY=eyJ... \
//     --dart-define=FIREBASE_API_KEY=AIza... \
//     --dart-define=FIREBASE_PROJECT_ID=linkup-93042 \
//     --dart-define=FIREBASE_MESSAGING_SENDER_ID=787897893552 \
//     --dart-define=FIREBASE_APP_ID=1:787...
//
// Pour le build release :
//   flutter build apk --dart-define=SUPABASE_URL=... (etc.)

class AppConfig {
  // ── Supabase ────────────────────────────────────────────────
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://oxuetccdzeumkfnqovrg.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im94dWV0Y2NkemV1bWtmbnFvdnJnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI3MDIxNDMsImV4cCI6MjA4ODI3ODE0M30.lJW4LynLxXzZ--XhANwJCulEt856njJqeT9BmzoQlrQ',
  );

  // ── Firebase ────────────────────────────────────────────────
  static const firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: 'AIzaSyA8Hx-evQFtm4OZeeXORrshQigtGkdBhZ4',
  );
  static const firebaseAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
    defaultValue: 'linkup-93042.firebaseapp.com',
  );
  static const firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'linkup-93042',
  );
  static const firebaseStorageBucket = String.fromEnvironment(
    'FIREBASE_STORAGE_BUCKET',
    defaultValue: 'linkup-93042.firebasestorage.app',
  );
  static const firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '787897893552',
  );
  static const firebaseAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '1:787897893552:web:c0c371e55516c332fdb175',
  );
}
