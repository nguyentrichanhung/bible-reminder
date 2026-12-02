import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, visibleForTesting;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'community_api.dart';
import 'community_config.dart';

enum SignInProvider { google, apple }

/// The sign-in boundary the Community screens use.
abstract interface class CommunityAuth {
  /// Null when signed out.
  String? get userId;

  Stream<String?> get userIdChanges;

  List<SignInProvider> get providers;

  /// False when the user cancels; throws [CommunityException] on failure.
  Future<bool> signIn(SignInProvider provider);

  Future<void> signOut();
}

/// The real sign-in: Google on every mobile platform, Apple as well on iOS.
/// Needs a device, so it is kept thin and covered end to end by hand.
class SupabaseCommunityAuth implements CommunityAuth {
  SupabaseCommunityAuth(
    SupabaseClient client,
    this._config,
    this._platform, {
    GoTrueClient? auth,
  }) : _auth = auth ?? client.auth;

  final CommunityConfig _config;
  final TargetPlatform _platform;
  final GoTrueClient _auth;

  /// google_sign_in requires `initialize` to run exactly once per process and
  /// to finish before any other call, so the attempt is shared by every
  /// instance rather than tracked per instance.
  static Future<void>? _googleInitialization;

  /// Test seam: forget the process-wide initialization so a test can start over.
  @visibleForTesting
  static void resetGoogleInitialization() => _googleInitialization = null;

  @override
  String? get userId => _auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges =>
      _auth.onAuthStateChange.map((state) => state.session?.user.id);

  @override
  List<SignInProvider> get providers => _platform == TargetPlatform.iOS
      ? const [SignInProvider.apple, SignInProvider.google]
      : const [SignInProvider.google];

  @override
  Future<bool> signIn(SignInProvider provider) async {
    try {
      switch (provider) {
        case SignInProvider.google:
          await _signInWithGoogle();
        case SignInProvider.apple:
          await _signInWithApple();
      }
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      throw const CommunityException(CommunityFailure.unavailable);
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) return false;
      throw const CommunityException(CommunityFailure.unavailable);
    } on CommunityException {
      rethrow;
    } catch (_) {
      throw const CommunityException(CommunityFailure.unavailable);
    }
  }

  Future<void> _signInWithGoogle() async {
    await _ensureGoogleInitialized();
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const CommunityException(CommunityFailure.unavailable);
    }
    // Supabase checks the token's at_hash claim against the access token.
    final authorization = await account.authorizationClient
        .authorizationForScopes(const []);
    await _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: authorization?.accessToken,
    );
  }

  // iOS: unverified — needs a device and the Sign in with Apple capability.
  Future<void> _signInWithApple() async {
    final rawNonce = generateNonce();
    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: const [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: sha256.convert(utf8.encode(rawNonce)).toString(),
    );
    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const CommunityException(CommunityFailure.unavailable);
    }
    await _auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    );
  }

  Future<void> _ensureGoogleInitialized() =>
      _googleInitialization ??= _initializeGoogle();

  Future<void> _initializeGoogle() async {
    try {
      await GoogleSignIn.instance.initialize(
        serverClientId: _config.googleWebClientId,
        // iOS: unverified — the iOS client id is required there, Android reads
        // it from its own configuration.
        clientId: _platform == TargetPlatform.iOS
            ? _config.googleIosClientId
            : null,
      );
    } catch (_) {
      // Let a later attempt try again instead of caching the failure.
      _googleInitialization = null;
      rethrow;
    }
  }

  @override
  Future<void> signOut() async {
    // Both sign-outs must be attempted: leaving a Google session behind after
    // the Supabase one is gone makes the next sign-in pick the wrong account.
    var failed = false;
    try {
      await _auth.signOut();
    } catch (_) {
      failed = true;
    }
    try {
      await _ensureGoogleInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      failed = true;
    }
    if (failed) throw const CommunityException(CommunityFailure.unavailable);
  }
}
