import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final networkUsage = RegExp(
    r'''(?:package:(?:http|dio)/|package:(?:supabase|supabase_flutter|google_sign_in|sign_in_with_apple)/|dart:_http|\bHttp(?:Client|Server|Overrides|Request|Response|Headers|Exception|Status|Date|ConnectionInfo)\b|\b(?:http|dio)\s*\.)''',
    caseSensitive: false,
  );

  /// The only place the Community client may live, and the file inside it that
  /// must stay free of Supabase so fakes and screens can import it.
  const communityDir = 'lib/community/';
  const pureApiFile = 'lib/community/community_api.dart';

  Iterable<File> libDartFiles() => Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>().where(
    (file) => file.path.endsWith('.dart'),
  );

  test('network detector catches common HTTP imports and calls', () {
    for (final source in [
      "import 'package:http/http.dart';",
      "import 'package:dio/dio.dart';",
      "import 'package:supabase/supabase.dart';",
      "import 'package:supabase_flutter/supabase_flutter.dart';",
      "import 'package:google_sign_in/google_sign_in.dart';",
      "import 'package:sign_in_with_apple/sign_in_with_apple.dart';",
      'HttpClient()',
      'HttpServer.bind(address, port)',
      'http.get(uri)',
      'dio.get(uri)',
    ]) {
      expect(networkUsage.hasMatch(source), isTrue, reason: source);
    }
  });

  test('network code lives only in lib/community/', () {
    final violations = <String>[];
    var sawClient = false;
    for (final file in libDartFiles()) {
      final path = file.path.replaceAll(r'\', '/');
      final allowed = path.startsWith(communityDir) && path != pureApiFile;
      if (allowed && path.endsWith('supabase_community_api.dart')) {
        sawClient = true;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!networkUsage.hasMatch(lines[i])) continue;
        if (allowed) continue;
        violations.add('$path:${i + 1}');
      }
    }
    expect(
      sawClient,
      isTrue,
      reason: 'The Supabase client is missing; this guard is not scanning it.',
    );
    expect(
      violations,
      isEmpty,
      reason:
          'Networking is allowed only in lib/community/ (and not in '
          'community_api.dart). Matches: ${violations.join(', ')}',
    );
  });

  test('only lib/main.dart outside lib/community imports supabase_flutter', () {
    final supabaseFlutter = RegExp(r'''package:supabase_flutter/''');
    final offenders = <String>[];
    for (final file in libDartFiles()) {
      final path = file.path.replaceAll(r'\', '/');
      if (path.startsWith(communityDir) || path == 'lib/main.dart') continue;
      if (supabaseFlutter.hasMatch(file.readAsStringSync())) {
        offenders.add(path);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'supabase_flutter may be imported only in lib/community/ and '
          'lib/main.dart (for Supabase.initialize). Offenders: '
          '${offenders.join(', ')}',
    );
  });
}
