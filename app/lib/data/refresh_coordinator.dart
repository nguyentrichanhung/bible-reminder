import '../domain/usage.dart';
import 'local_store.dart';
import 'usage_source.dart';

class RefreshCoordinator {
  RefreshCoordinator({required this.source, required this.store});
  final UsageSource source;
  final LocalStore store;
  Future<void> _tail = Future.value();

  Future<UsageDay> refresh(
    DayWindow day, {
    required DateTime observedAt,
    required int goalMinutes,
    required bool isToday,
  }) {
    final result = _tail.then((_) async {
      final usage = await source.readDay(day);
      if (source.countsAsMeasurement && usage.status == UsageStatus.measured) {
        final observed = UsageDay(
          localDateKey: usage.localDateKey,
          status: usage.status,
          seconds: usage.seconds,
          observedAt: observedAt,
        );
        await store.upsertMeasuredDay(
          observed,
          goalMinutes: goalMinutes,
          isToday: isToday,
          now: observedAt,
        );
        return observed;
      }
      return usage;
    });
    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }
}
