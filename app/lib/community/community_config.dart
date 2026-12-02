/// Build-time Community settings. Pass them with
/// `--dart-define-from-file=config/community.test.json` (or
/// `config/community.prod.json`); copy `config/community.example.json` to
/// start. Both real names are gitignored.
class CommunityConfig {
  const CommunityConfig({
    required this.url,
    required this.anonKey,
    required this.googleWebClientId,
    required this.googleIosClientId,
  });

  static CommunityConfig fromEnvironment() => const CommunityConfig(
    url: String.fromEnvironment('SUPABASE_URL'),
    anonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    googleWebClientId: String.fromEnvironment('GOOGLE_WEB_CLIENT_ID'),
    googleIosClientId: String.fromEnvironment('GOOGLE_IOS_CLIENT_ID'),
  );

  final String url;
  final String anonKey;
  final String googleWebClientId;
  final String googleIosClientId;

  /// Community stays off in builds without a server url, key and web client id.
  bool get isConfigured =>
      url.isNotEmpty && anonKey.isNotEmpty && googleWebClientId.isNotEmpty;
}
