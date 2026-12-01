import 'package:flutter/services.dart';

/// An installed app that can be opened from the launcher.
class ReaderApp {
  const ReaderApp({required this.package, required this.label, this.icon});

  final String package;
  final String label;
  final Uint8List? icon;
}

const _channel = MethodChannel('vn.biblereminder/usage');

/// YouVersion, the most common Vietnamese reading app.
const youVersionPackage = 'com.sirma.mobile.bible.android';

Future<List<ReaderApp>> listReaderApps() async {
  try {
    final apps =
        await _channel.invokeListMethod<Map<Object?, Object?>>(
          'listLaunchableApps',
        ) ??
        const [];
    return [
      for (final app in apps)
        if (app['package'] is String && app['label'] is String)
          ReaderApp(
            package: app['package']! as String,
            label: app['label']! as String,
            icon: app['icon'] as Uint8List?,
          ),
    ];
  } on MissingPluginException {
    return [];
  } on PlatformException {
    return [];
  }
}

bool isBibleApp(ReaderApp app) =>
    app.label.toLowerCase().contains('bible') ||
    app.package == youVersionPackage;

/// Bible apps first, everything else after, each group in the input order.
List<ReaderApp> rankReaderApps(List<ReaderApp> apps) => [
  ...apps.where(isBibleApp),
  ...apps.where((app) => !isBibleApp(app)),
];
