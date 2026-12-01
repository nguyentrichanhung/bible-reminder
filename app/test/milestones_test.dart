import 'dart:io';

import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/domain/album.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/milestones.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:bible_reminder/ui/widgets/milestone_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late LocalStore store;
  final t0 = DateTime.utc(2026, 11, 28, 12);
  final t1 = DateTime.utc(2026, 11, 29, 12);
  UsageDay measured(String date, int seconds) => UsageDay(
    localDateKey: date,
    status: UsageStatus.measured,
    seconds: seconds,
  );
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bible-milestones-');
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${directory.path}/test.db',
    );
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('codes for paintings, sets, goal days and hours', () {
    final album = Album.evaluate(240 * 60, {});
    expect(achievedCodes(album: album, goalDays: 7), {
      'painting:seed',
      'painting:sea',
      'painting:valley',
      'set:peace',
      'goal-days:1',
      'goal-days:7',
    });
    expect(
      achievedCodes(album: Album.evaluate(600 * 60, {}), goalDays: 0),
      contains('hours:10'),
    );
  });

  test('labels name the painting, set, days or hours', () {
    expect(kindOf('painting:seed'), MilestoneKind.painting);
    expect(kindOf('set:peace'), MilestoneKind.set);
    expect(kindOf('goal-days:30'), MilestoneKind.goalDays);
    expect(kindOf('hours:50'), MilestoneKind.hours);
    expect(milestoneLabel('painting:seed'), S.completed('The Seed'));
    expect(milestoneLabel('set:peace'), S.completed('From Seed to Peace'));
    expect(milestoneLabel('goal-days:1'), '1 day');
    expect(milestoneLabel('hours:50'), '50 hours');
  });

  test('store records a milestone once with its date and it stays', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 3600),
      goalMinutes: 60,
      isToday: true,
      now: t0,
    );
    final first = (await store.readMilestones()).singleWhere(
      (milestone) => milestone.code == 'painting:seed',
    );
    expect(first.achievedAt, t0);
    expect(first.seen, isFalse);

    await store.upsertMeasuredDay(
      measured('2026-11-28', 3700),
      goalMinutes: 60,
      isToday: true,
      now: t1,
    );
    final again = (await store.readMilestones()).singleWhere(
      (milestone) => milestone.code == 'painting:seed',
    );
    expect(again.achievedAt, t0);
    expect(again.seen, isFalse);
  });

  test('a day that reaches its goal records goal days', () async {
    await store.saveGoal(Goal.parse('15')!);
    await store.upsertMeasuredDay(
      measured('2026-11-28', 900),
      goalMinutes: 15,
      isToday: true,
      now: t0,
    );
    expect(
      (await store.readMilestones()).map((milestone) => milestone.code),
      contains('goal-days:1'),
    );
  });

  test('markMilestonesSeen flags the given codes', () async {
    await store.upsertMeasuredDay(
      measured('2026-11-28', 3600),
      goalMinutes: 60,
      isToday: true,
      now: t0,
    );
    await store.markMilestonesSeen({'painting:seed'});
    final seed = (await store.readMilestones()).singleWhere(
      (milestone) => milestone.code == 'painting:seed',
    );
    expect(seed.seen, isTrue);
  });

  testWidgets('goal-days card text', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: MilestoneCard(
              code: 'goal-days:30',
              album: Album.evaluate(0, {}),
            ),
          ),
        ),
      ),
    );
    expect(find.text('30 days'), findsOneWidget);
    expect(find.text(S.ofGoalDays), findsOneWidget);
  });

  testWidgets('painting card shows the painting, title, verse and reference', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: MilestoneCard(
              code: 'painting:seed',
              album: Album.evaluate(3600, {}),
            ),
          ),
        ),
      ),
    );
    expect(find.text('The Seed'), findsOneWidget);
    expect(find.text('Mark 4:28'), findsOneWidget);
  });
}
