import '../domain/usage.dart';
import 'usage_source.dart';

/// Unverified iOS integration point: implement [readDay] using only an approved
/// Screen Time capability, preserving non-measured statuses without minutes;
/// report rendering and authorization also require verified native integration.
class IOSUsageSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}
