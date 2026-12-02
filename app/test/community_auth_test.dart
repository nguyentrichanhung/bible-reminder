import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const config = CommunityConfig(
    url: '',
    anonKey: '',
    googleWebClientId: '',
    googleIosClientId: '',
  );

  SupabaseClient client() => SupabaseClient('http://localhost', 'anon');

  test('Android offers Google alone, iOS offers Apple then Google', () {
    expect(
      SupabaseCommunityAuth(client(), config, TargetPlatform.android).providers,
      [SignInProvider.google],
    );
    expect(SupabaseCommunityAuth(client(), config, TargetPlatform.iOS).providers, [
      SignInProvider.apple,
      SignInProvider.google,
    ]);
  });

  test('starts signed out with no user id', () {
    expect(
      SupabaseCommunityAuth(client(), config, TargetPlatform.android).userId,
      isNull,
    );
  });
}
