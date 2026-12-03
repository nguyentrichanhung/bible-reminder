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
    this.countFrom,
  }) {
    if (!startUtc.isUtc || !endUtc.isUtc || !startUtc.isBefore(endUtc)) {
      throw ArgumentError('Expected an ordered UTC window');
    }
    if (countFrom != null && !countFrom!.isUtc) {
      throw ArgumentError('Expected a UTC cutoff');
    }
  }
  final String localDateKey;
  final DateTime startUtc;
  final DateTime endUtc;

  /// R34: the instant this window counts from. The window stays the whole day so
  /// the source can still corroborate the day's aggregate before clipping.
  final DateTime? countFrom;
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
