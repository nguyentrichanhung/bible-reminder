import 'package:flutter/services.dart';

import '../domain/usage.dart';
import 'usage_source.dart';

class AndroidUsageSource implements UsageSource {
  AndroidUsageSource({required this.readerPackage});

  @override
  bool get countsAsMeasurement => true;

  final String readerPackage;
  static const _channel = MethodChannel('vn.biblereminder/usage');

  @override
  Future<UsageDay> readDay(DayWindow day) async {
    UsageDay unavailable() => UsageDay(
      localDateKey: day.localDateKey,
      status: UsageStatus.unavailable,
    );
    if (readerPackage.trim().isEmpty) return unavailable();
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'readSelectedAppDay',
        {
          'package': readerPackage,
          'date': day.localDateKey,
          'startUtcMs': day.startUtc.millisecondsSinceEpoch,
          'endUtcMs': day.endUtc.millisecondsSinceEpoch,
          'countFromMs': day.countFrom?.millisecondsSinceEpoch,
        },
      );
      if (result == null || result['date'] != day.localDateKey) {
        return unavailable();
      }
      final status = switch (result['status']) {
        'measured' => UsageStatus.measured,
        'permissionMissing' => UsageStatus.permissionMissing,
        'pending' => UsageStatus.pending,
        'readerMissing' => UsageStatus.readerMissing,
        _ => UsageStatus.unavailable,
      };
      final seconds = result['seconds'];
      if (status == UsageStatus.measured && (seconds is! int || seconds < 0)) {
        return unavailable();
      }
      return UsageDay(
        localDateKey: day.localDateKey,
        status: status,
        seconds: status == UsageStatus.measured ? seconds as int : null,
      );
    } on PlatformException {
      return unavailable();
    } on MissingPluginException {
      return unavailable();
    }
  }
}
