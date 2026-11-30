import 'goal.dart';
import 'usage.dart';

class GoalProgress {
  GoalProgress.from(Goal goal, UsageDay usage)
    : minutes = usage.status == UsageStatus.measured
          ? usage.seconds! ~/ 60
          : null,
      fraction = usage.status == UsageStatus.measured
          ? (usage.seconds! / (goal.minutes * 60)).clamp(0.0, 1.0)
          : null;

  final int? minutes;
  final double? fraction;
}
