import 'package:bible_reminder/community/community_config.dart';
import 'package:bible_reminder/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _unset = CommunityConfig(
  url: '',
  anonKey: '',
  googleWebClientId: '',
  googleIosClientId: '',
);

const _configured = CommunityConfig(
  url: 'https://example.supabase.co',
  anonKey: 'anon-key',
  googleWebClientId: 'web-client',
  googleIosClientId: '',
);

void main() {
  // Supabase.initialize registers a lifecycle listener, which needs the binding.
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('a build without community settings starts nothing', () async {
    expect(await initCommunity(_unset), isFalse);
  });

  test(
    'a configured build starts Supabase and keeps working on a retry',
    () async {
      expect(await initCommunity(_configured), isTrue);
      expect(Supabase.instance.client.auth.currentUser, isNull);
      expect(await initCommunity(_configured), isTrue);
    },
  );
}
