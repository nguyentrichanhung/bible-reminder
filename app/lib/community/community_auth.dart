import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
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
  SupabaseCommunityAuth(this._client, this._config, this._platform);

  final SupabaseClient _client;
  final CommunityConfig _config;
  final TargetPlatform _platform;

  bool _googleInitialized = false;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges =>
      _client.auth.onAuthStateChange.map((state) => state.session?.user.id);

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
    if (!_googleInitialized) {
      // initialize() must run exactly once per process, before authenticate().
      await GoogleSignIn.instance.initialize(
        serverClientId: _config.googleWebClientId,
        clientId: _platform == TargetPlatform.iOS
            ? _config.googleIosClientId
            : null,
      );
      _googleInitialized = true;
    }
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const CommunityException(CommunityFailure.unavailable);
    }
    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }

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
    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    );
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
    await GoogleSignIn.instance.signOut();
  }
}
