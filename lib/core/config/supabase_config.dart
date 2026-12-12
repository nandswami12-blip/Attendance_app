/// Supabase project credentials (100% Free Plan - no credit card required).
/// Replace these with your Supabase Project URL and Anon Key from:
/// Supabase Dashboard -> Project Settings -> API
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://hrvjhruffwjpnejbptgm.supabase.co',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_MQuB8fwU6K9akNn5yVioAQ_K3ZRt_gh',
  );

  static bool get isConfigured =>
      !url.contains('YOUR_PROJECT_ID') &&
      !anonKey.contains('YOUR_SUPABASE_ANON_KEY');
}
