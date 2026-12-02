import '../ui/strings.dart';
import 'album.dart';

class Milestone {
  const Milestone(this.code, this.achievedAt, this.seen);
  final String code;
  final DateTime achievedAt;
  final bool seen;
}

enum MilestoneKind { painting, set, goalDays, hours }

const _goalDayCodes = [1, 7, 30, 100, 365];
const _hourCodes = [10, 50, 100];

MilestoneKind kindOf(String code) => switch (code.split(':').first) {
  'painting' => MilestoneKind.painting,
  'set' => MilestoneKind.set,
  'goal-days' => MilestoneKind.goalDays,
  'hours' => MilestoneKind.hours,
  _ => throw ArgumentError.value(code, 'code', 'Unknown milestone'),
};

/// True when the whole code names a milestone this build knows: a newer app can
/// post a known kind with a value this build has no card for.
bool isKnownCode(String code) {
  final MilestoneKind kind;
  try {
    kind = kindOf(code);
  } on ArgumentError {
    return false;
  }
  final value = code.substring(code.indexOf(':') + 1);
  return switch (kind) {
    MilestoneKind.painting => albumPictures.any(
      (picture) => picture.id == value,
    ),
    MilestoneKind.set => paintingSets.any((set) => set.id == value),
    MilestoneKind.goalDays => _goalDayCodes.contains(int.tryParse(value)),
    MilestoneKind.hours => _hourCodes.contains(int.tryParse(value)),
  };
}

Set<String> achievedCodes({required Album album, required int goalDays}) {
  final complete = {
    for (final state in album.pictures)
      if (state.complete) state.picture.id,
  };
  return {
    for (final id in complete) 'painting:$id',
    for (final set in paintingSets)
      if (set.pictures.every((picture) => complete.contains(picture.id)))
        'set:${set.id}',
    for (final n in _goalDayCodes)
      if (n <= goalDays) 'goal-days:$n',
    for (final n in _hourCodes)
      if (album.totalSeconds >= n * 3600) 'hours:$n',
  };
}

String milestoneLabel(String code) {
  final value = code.substring(code.indexOf(':') + 1);
  return switch (kindOf(code)) {
    MilestoneKind.painting => S.completed(
      albumPictures.firstWhere((picture) => picture.id == value).title,
    ),
    MilestoneKind.set => S.completed(
      paintingSets.firstWhere((set) => set.id == value).title,
    ),
    MilestoneKind.goalDays => S.days(int.parse(value)),
    MilestoneKind.hours => S.hours(int.parse(value)),
  };
}

/// The line a post shows under its milestone: `completed a painting`.
String kindLabel(MilestoneKind kind) => switch (kind) {
  MilestoneKind.painting => S.kindPainting,
  MilestoneKind.set => S.kindSet,
  MilestoneKind.goalDays || MilestoneKind.hours => S.kindMilestone,
};
