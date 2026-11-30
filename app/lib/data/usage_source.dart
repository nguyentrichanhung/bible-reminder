import '../domain/usage.dart';

abstract interface class UsageSource {
  Future<UsageDay> readDay(DayWindow day);
}
