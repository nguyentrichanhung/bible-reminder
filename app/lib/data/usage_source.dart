import '../domain/usage.dart';

abstract interface class UsageSource {
  bool get countsAsMeasurement;
  Future<UsageDay> readDay(DayWindow day);
}
