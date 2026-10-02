class SupabaseConfig {
  static const String url =
    'https://brhhebkaqcvixoahhdac.supabase.co';

  static const String publishableKey =
    'sb_publishable_W7hTUIgp8OkA-7ogOsBhFA_ZzXOFVIT';

  static bool get isConfigured {
    return url.isNotEmpty && publishableKey.isNotEmpty;
  }
}
