import 'package:bible_reminder/community/community_api.dart';
import 'package:bible_reminder/community/community_auth.dart';
import 'package:bible_reminder/community/community_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _config = CommunityConfig(
  url: '',
  anonKey: '',
  googleWebClientId: 'web-client',
  googleIosClientId: 'ios-client',
);

/// The plugin's own test seam: the platform implementation behind
/// `GoogleSignIn.instance`.
class FakeGoogleSignIn extends GoogleSignInPlatform {
  int initCount = 0;
  int signOutCount = 0;
  bool failInit = false;
  Object? authenticateError;
  String? accessToken;

  @override
  Future<void> init(InitParameters params) async {
    initCount++;
    if (failInit) {
      throw const GoogleSignInException(
        code: GoogleSignInExceptionCode.providerConfigurationError,
      );
    }
  }

  @override
  Future<AuthenticationResults> authenticate(
    AuthenticateParameters params,
  ) async {
    final error = authenticateError;
    if (error != null) throw error;
    return const AuthenticationResults(
      user: GoogleSignInUserData(email: 'reader@example.com', id: 'google-1'),
      authenticationTokens: AuthenticationTokenData(idToken: 'id-token'),
    );
  }

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    final token = accessToken;
    return token == null
        ? null
        : ClientAuthorizationTokenData(accessToken: token);
  }

  @override
  Future<void> signOut(SignOutParams params) async => signOutCount++;

  @override
  bool supportsAuthenticate() => true;

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) => null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

/// Records what reaches Supabase and can fail sign-out on demand.
class FakeAuth extends GoTrueClient {
  FakeAuth() : super(url: 'http://localhost', autoRefreshToken: false);

  final signInCalls = <Map<String, Object?>>[];
  int signOutCount = 0;
  Object? signOutError;

  @override
  Future<AuthResponse> signInWithIdToken({
    required OAuthProvider provider,
    required String idToken,
    String? accessToken,
    String? nonce,
    String? captchaToken,
  }) async {
    signInCalls.add({
      'provider': provider,
      'idToken': idToken,
      'accessToken': accessToken,
    });
    return AuthResponse();
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    signOutCount++;
    final error = signOutError;
    if (error != null) throw error;
  }
}

void main() {
  late FakeGoogleSignIn google;

  SupabaseCommunityAuth auth({
    FakeAuth? supabase,
    TargetPlatform platform = TargetPlatform.android,
  }) => SupabaseCommunityAuth(
    SupabaseClient(
      'http://localhost',
      'anon',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    ),
    _config,
    platform,
    auth: supabase ?? FakeAuth(),
  );

  setUp(() {
    google = FakeGoogleSignIn();
    GoogleSignInPlatform.instance = google;
    SupabaseCommunityAuth.resetGoogleInitialization();
  });

  test('Android offers Google alone, iOS offers Apple then Google', () {
    expect(auth().providers, [SignInProvider.google]);
    expect(auth(platform: TargetPlatform.iOS).providers, [
      SignInProvider.apple,
      SignInProvider.google,
    ]);
  });

  test('starts signed out with no user id', () {
    expect(auth().userId, isNull);
  });

  test(
    'Google initialises the plugin once and sends id and access tokens',
    () async {
      final supabase = FakeAuth();
      google.accessToken = 'access-token';

      expect(
        await auth(supabase: supabase).signIn(SignInProvider.google),
        isTrue,
      );
      expect(
        await auth(supabase: supabase).signIn(SignInProvider.google),
        isTrue,
      );

      expect(google.initCount, 1);
      expect(supabase.signInCalls, [
        {
          'provider': OAuthProvider.google,
          'idToken': 'id-token',
          'accessToken': 'access-token',
        },
        {
          'provider': OAuthProvider.google,
          'idToken': 'id-token',
          'accessToken': 'access-token',
        },
      ]);
    },
  );

  test('a missing access token is allowed', () async {
    final supabase = FakeAuth();
    google.accessToken = null;

    expect(
      await auth(supabase: supabase).signIn(SignInProvider.google),
      isTrue,
    );
    expect(supabase.signInCalls.single['accessToken'], isNull);
  });

  test('a cancelled Google sign-in reports false', () async {
    google.authenticateError = const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
    );

    expect(await auth().signIn(SignInProvider.google), isFalse);
  });

  test(
    'a failed Google initialisation is retried by the next attempt',
    () async {
      google.failInit = true;
      await expectLater(
        auth().signIn(SignInProvider.google),
        throwsA(
          isA<CommunityException>().having(
            (CommunityException error) => error.failure,
            'failure',
            CommunityFailure.unavailable,
          ),
        ),
      );

      google.failInit = false;
      expect(await auth().signIn(SignInProvider.google), isTrue);
      expect(google.initCount, 2);
    },
  );

  test('sign-out clears both sides', () async {
    final supabase = FakeAuth();

    await auth(supabase: supabase).signOut();

    expect(supabase.signOutCount, 1);
    expect(google.signOutCount, 1);
  });

  test(
    'sign-out still clears Google when Supabase fails, then reports it',
    () async {
      final supabase = FakeAuth()..signOutError = AuthException('offline');

      await expectLater(
        auth(supabase: supabase).signOut(),
        throwsA(
          isA<CommunityException>().having(
            (CommunityException error) => error.failure,
            'failure',
            CommunityFailure.unavailable,
          ),
        ),
      );

      expect(supabase.signOutCount, 1);
      expect(google.initCount, 1);
      expect(google.signOutCount, 1);
    },
  );
}
