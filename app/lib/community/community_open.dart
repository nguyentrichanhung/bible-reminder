import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_api.dart';
import 'community_auth.dart';
import 'community_config.dart';
import 'supabase_community_api.dart';
import 'unavailable_on_5xx_client.dart';

/// Opens the real server. The first Community start runs this, so a phone that
/// never opens Community makes no network call (R24).
Future<(CommunityApi, CommunityAuth)> openCommunity(
  CommunityConfig config,
  TargetPlatform platform,
) async {
  // Called again on a later start attempt: the SDK skips a second init.
  await Supabase.initialize(
    url: config.url,
    publishableKey: config.anonKey,
    httpClient: UnavailableOn5xxClient(),
  );
  final client = Supabase.instance.client;
  return (
    SupabaseCommunityApi((fn, params) => client.rpc(fn, params: params)),
    SupabaseCommunityAuth(client, config, platform),
  );
}
