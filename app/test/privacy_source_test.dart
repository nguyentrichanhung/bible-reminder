import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final networkUsage = RegExp(
    r'''(?:package:(?:http|dio)/|dart:_http|\bHttp(?:Client|Server|Overrides|Request|Response|Headers|Exception|Status|Date|ConnectionInfo)\b|\b(?:http|dio)\s*\.)''',
    caseSensitive: false,
  );

  test('network detector catches common HTTP imports and calls', () {
    for (final source in [
      "import 'package:http/http.dart';",
      "import 'package:dio/dio.dart';",
      'HttpClient()',
      'HttpServer.bind(address, port)',
      'http.get(uri)',
      'dio.get(uri)',
    ]) {
      expect(networkUsage.hasMatch(source), isTrue, reason: source);
    }
  });

  test('lib Dart source has no matches for common HTTP imports and calls', () {
    final violations = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (networkUsage.hasMatch(lines[i])) {
          violations.add('${file.path}:${i + 1}');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason:
          'Remove HTTP networking from lib; the MVP must remain private. '
          'If networking is genuinely needed, obtain privacy approval and update this guard. '
          'Matches: ${violations.join(', ')}',
    );
  });
}
