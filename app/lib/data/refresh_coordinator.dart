import '../domain/usage.dart';
import 'local_store.dart';
import 'usage_source.dart';

class RefreshCoordinator {
  RefreshCoordinator({
    required this.source,
    required this.store,
    required this.sourceKey,
  });
  final UsageSource source;
  final LocalStore store;
  final String sourceKey;
  Future<void> _tail = Future.value();

  Future<UsageDay> refresh(DayWindow day) {
    final result = _tail.then((_) async {
      final usage = await source.readDay(day);
      if (source.countsAsMeasurement && usage.status == UsageStatus.measured) {
        await store.upsertMeasuredDay(sourceKey, usage);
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
