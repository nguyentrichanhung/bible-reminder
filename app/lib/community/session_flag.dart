import 'package:shared_preferences/shared_preferences.dart';

/// Whether this phone holds a Community session, kept by the app itself so
/// Settings can answer without starting Supabase, whose own record is private
/// (R24).
class SessionFlag {
  SessionFlag({required this.value});

  /// The launch value, kept current as the session comes and goes.
  bool value;

  static const _key = 'community.signedIn';

  /// Reads the flag from this phone. Local only: no SDK, no network.
  static Future<SessionFlag> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return SessionFlag(value: prefs.getBool(_key) ?? false);
    } catch (_) {
      // An unreadable store only costs the Settings entry point.
      return SessionFlag(value: false);
    }
  }

  /// Records whether a session is held. A store that refuses the write is
  /// ignored: the SDK's session is the truth, this is the next launch's hint.
  Future<void> write(bool signedIn) async {
    value = signedIn;
    try {
      final prefs = await SharedPreferences.getInstance();
      await (signedIn ? prefs.setBool(_key, true) : prefs.remove(_key));
    } catch (_) {
      // See above: a lost hint only costs the Settings entry point.
    }
  }
}
