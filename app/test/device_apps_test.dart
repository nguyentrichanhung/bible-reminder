import 'dart:typed_data';

import 'package:bible_reminder/data/device_apps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const chrome = ReaderApp(package: 'com.android.chrome', label: 'Chrome');
  const gateway = ReaderApp(package: 'com.biblegateway.app', label: 'Bible Gateway');
  final youVersion = ReaderApp(
    package: 'com.sirma.mobile.bible.android',
    label: 'YouVersion',
    icon: Uint8List.fromList([1, 2, 3]),
  );
  const notes = ReaderApp(package: 'com.example.notes', label: 'Notes');

  test('rankReaderApps puts Bible apps first and keeps the rest in order', () {
    final ranked = rankReaderApps([chrome, gateway, youVersion, notes]);

    expect(ranked, [gateway, youVersion, chrome, notes]);
  });

  test('isBibleApp matches a Bible label or the YouVersion package', () {
    expect(isBibleApp(gateway), isTrue);
    expect(isBibleApp(youVersion), isTrue);
    expect(isBibleApp(chrome), isFalse);
  });
}
