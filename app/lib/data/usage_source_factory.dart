import 'package:flutter/foundation.dart';

import '../domain/usage.dart';
import 'android_usage_source.dart';
import 'ios_usage_source.dart';
import 'usage_source.dart';

UsageSource createUsageSource({
  required TargetPlatform platform,
  required String readerPackage,
}) {
  if (platform == TargetPlatform.android) {
    return AndroidUsageSource(readerPackage: readerPackage);
  }
  if (platform == TargetPlatform.iOS) {
    return IOSUsageSource();
  }
  return _UnavailableUsageSource();
}

class _UnavailableUsageSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}
