// Keys come from --dart-define (Netlify / CI builds) or from the defaults below.
// For a local Android run, paste your keys into the defaultValue strings.
// If this file goes to GitHub, keep placeholders here and set Netlify environment variables instead.
class Secrets {
  // Supabase dashboard > Project Settings > API Keys
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL',
      defaultValue: 'https://YOUR_PROJECT_REF.supabase.co');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY',
      defaultValue: 'YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY');
  // Only for Android push notifications (Firebase Cloud Messaging). Not used on web.
  // Leave unchanged to run without push.
  static const firebaseApiKey = 'YOUR_FIREBASE_API_KEY';
  static const firebaseAppId = 'YOUR_FIREBASE_APP_ID';
  static const firebaseSenderId = 'YOUR_MESSAGING_SENDER_ID';
  static const firebaseProjectId = 'YOUR_FIREBASE_PROJECT_ID';
  // Google AI Studio key (AI gist, translation, classification)
  static const geminiApiKey = String.fromEnvironment('GEMINI_API_KEY',
      defaultValue: 'YOUR_GEMINI_API_KEY');
  static const geminiModel = String.fromEnvironment('GEMINI_MODEL',
      defaultValue: 'gemini-2.5-flash-lite');
  // Optional: the Gemini text-to-speech model. Leave empty and the app tries the known ones.
  static const geminiTtsModel = String.fromEnvironment('GEMINI_TTS_MODEL', defaultValue: '');
}