import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _networkUsage = RegExp(
  r'''(?:package:(?:http|dio)/|package:(?:supabase|supabase_flutter|google_sign_in|sign_in_with_apple)/|dart:_http|\bHttp(?:Client|Server|Overrides|Request|Response|Headers|Exception|Status|Date|ConnectionInfo)\b|\b(?:http|dio)\s*\.)''',
  caseSensitive: false,
);

final _supabaseFlutterImport = RegExp(r'''package:supabase_flutter/''');

/// The only place the Community client may live, and the file inside it that
/// must stay free of Supabase so fakes and screens can import it.
const _communityDir = 'lib/community/';
const _pureApiFile = 'lib/community/community_api.dart';

/// Whether a network-detector match on [line] of [path] is allowed. Launch
/// opens no SDK (R24), so nothing outside the Community directory may match.
bool networkAllowed(String path, String line) {
  final file = path.replaceAll(r'\', '/');
  if (file.startsWith(_communityDir)) return file != _pureApiFile;
  return false;
}

Iterable<File> _libDartFiles() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));

String _normalised(File file) => file.path.replaceAll(r'\', '/');

void main() {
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
      expect(_networkUsage.hasMatch(source), isTrue, reason: source);
    }
  });

  test('launch code may not touch the network', () {
    const import = "import 'package:supabase_flutter/supabase_flutter.dart';";
    const opener = 'lib/community/community_open.dart';
    expect(networkAllowed('lib/main.dart', import), isFalse);
    expect(
      networkAllowed('lib/main.dart', 'Supabase.initialize(url: url)'),
      isFalse,
    );
    expect(networkAllowed('lib/screens/today_screen.dart', import), isFalse);
    expect(networkAllowed(_pureApiFile, import), isFalse);
    expect(networkAllowed(opener, import), isTrue);
    expect(
      networkAllowed(opener, 'httpClient: UnavailableOn5xxClient(),'),
      isTrue,
    );
  });

  test('network code lives only in lib/community/', () {
    final violations = <String>[];
    var sawClient = false;
    for (final file in _libDartFiles()) {
      final path = _normalised(file);
      if (path.endsWith('community/supabase_community_api.dart')) {
        sawClient = true;
      }
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!_networkUsage.hasMatch(lines[i])) continue;
        if (networkAllowed(path, lines[i])) continue;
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

  test('only lib/community imports supabase_flutter', () {
    final offenders = [
      for (final file in _libDartFiles())
        if (!_normalised(file).startsWith(_communityDir) &&
            _supabaseFlutterImport.hasMatch(file.readAsStringSync()))
          _normalised(file),
    ];
    expect(
      offenders,
      isEmpty,
      reason:
          'supabase_flutter may be imported only in lib/community/. '
          'Offenders: ${offenders.join(', ')}',
    );
  });
}
