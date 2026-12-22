/// Derleme zamanı yapılandırması. Değerler `--dart-define-from-file=.env.json`
/// ile verilir; servis (gizli) anahtarları ASLA buraya konmaz.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const revenueCatAppleKey = String.fromEnvironment('REVENUECAT_APPLE_KEY');
  static const revenueCatGoogleKey = String.fromEnvironment('REVENUECAT_GOOGLE_KEY');
  static const revenueCatEntitlement = String.fromEnvironment('REVENUECAT_ENTITLEMENT_ID', defaultValue: 'family');
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseAndroidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const firebaseIosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const admobBannerIos = String.fromEnvironment('ADMOB_BANNER_IOS');
  static const admobBannerAndroid = String.fromEnvironment('ADMOB_BANNER_ANDROID');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL');
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL');
  static const termsUrl = String.fromEnvironment('TERMS_URL');

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  /// Sunucuda GEMINI_API_KEY kuruluysa derlemede true verilir.
  /// false iken sesle anlatma seçeneği hiç görünmez (çalışmayan düğme olmaz).
  static const aiEnabled = bool.fromEnvironment('AI_ENABLED');
  static bool get hasPurchases => revenueCatAppleKey.isNotEmpty || revenueCatGoogleKey.isNotEmpty;
  static const appleEula = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  static bool get hasFirebase => firebaseApiKey.isNotEmpty && firebaseProjectId.isNotEmpty;
  static const authRedirect = 'emuyuva://auth-callback';
}
