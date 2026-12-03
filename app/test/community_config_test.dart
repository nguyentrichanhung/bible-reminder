import 'package:bible_reminder/community/community_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('is unconfigured until the url, key and web client id are all set', () {
    const missingUrl = CommunityConfig(
      url: '',
      anonKey: 'k',
      googleWebClientId: 'w',
      googleIosClientId: '',
    );
    expect(missingUrl.isConfigured, isFalse);

    const missingKey = CommunityConfig(
      url: 'https://example.supabase.co',
      anonKey: '',
      googleWebClientId: 'w',
      googleIosClientId: '',
    );
    expect(missingKey.isConfigured, isFalse);

    const missingWebClientId = CommunityConfig(
      url: 'https://example.supabase.co',
      anonKey: 'k',
      googleWebClientId: '',
      googleIosClientId: '',
    );
    expect(missingWebClientId.isConfigured, isFalse);

    const configured = CommunityConfig(
      url: 'https://example.supabase.co',
      anonKey: 'k',
      googleWebClientId: 'w',
      googleIosClientId: '',
    );
    expect(configured.isConfigured, isTrue);
  });
}
