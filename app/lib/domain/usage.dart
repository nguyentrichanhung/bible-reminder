enum UsageStatus {
  measured,
  permissionMissing,
  pending,
  unavailable,
  reportOnly,
  readerMissing,
}

class DayWindow {
  DayWindow({
    required this.localDateKey,
    required this.startUtc,
    required this.endUtc,
  }) {
    if (!startUtc.isUtc || !endUtc.isUtc || !startUtc.isBefore(endUtc)) {
      throw ArgumentError('Expected an ordered UTC window');
    }
  }
  final String localDateKey;
  final DateTime startUtc;
  final DateTime endUtc;
}

class UsageDay {
  UsageDay({
    required this.localDateKey,
    required this.status,
    this.seconds,
    this.observedAt,
    this.goalMinutes,
  }) {
    if (status == UsageStatus.measured
        ? seconds == null || seconds! < 0
        : seconds != null || observedAt != null || goalMinutes != null) {
      throw ArgumentError('Only measured days have non-negative seconds');
    }
  }
  final String localDateKey;
  final UsageStatus status;
  final int? seconds;
  final DateTime? observedAt;
  final int? goalMinutes;
}
