import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class UnavailableSource implements UsageSource {
  @override
  bool get countsAsMeasurement => false;

  @override
  Future<UsageDay> readDay(DayWindow day) async =>
      UsageDay(localDateKey: day.localDateKey, status: UsageStatus.unavailable);
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  late LocalStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${dir.path}/test.db',
    );
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  AppController controller() => AppController(
    store: store,
    sourceFor: (_) => UnavailableSource(),
    platform: TargetPlatform.android,
  );

  testWidgets('a failed store open shows a data-preserving startup error', (
    tester,
  ) async {
    var attempts = 0;
    await startApp(() async {
      attempts++;
      throw StateError('incompatible database');
    });
    await tester.pumpAndSettle();
    expect(find.text(S.cantOpenData), findsOneWidget);
    expect(find.text('Thiết lập mục tiêu'), findsNothing);
    expect(attempts, 1);
  });
  testWidgets('first launch shows the start screen', (tester) async {
    final app = controller();
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp(controller: app));
      await app.load();
    });
    await tester.pumpAndSettle();
    expect(find.text(S.goalTitle), findsOneWidget);
    expect(find.text(S.cont), findsOneWidget);
  });
  testWidgets(
    'saving the first goal keeps onboarding open at the reader step',
    (tester) async {
      final app = controller();
      await tester.runAsync(() async {
        await tester.pumpWidget(MyApp(controller: app));
        await app.load();
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.enterText(find.byType(TextField), '20');
        await tester.tap(find.text(S.cont));
        // The save writes to a real store and the screen advances only after
        // the write, so let both futures complete off the fake-async zone.
        for (
          var waits = 0;
          waits < 100 && find.text(S.readerTitle).evaluate().isEmpty;
          waits++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      expect(app.goal?.minutes, 20);
      expect(find.text(S.readerTitle), findsOneWidget);
      expect(find.text(S.tabs.first), findsNothing);
    },
  );
  testWidgets('the production controller carries the reminder channel', (
    tester,
  ) async {
    late Directory dir;
    late LocalStore store;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp();
      store = await LocalStore.open(
        databaseFactory: databaseFactoryFfi,
        path: '${dir.path}/app.db',
      );
      await store.saveGoal(Goal.parse('20')!);
      await store.writeSetting(Setting.readerPackage, 'com.reader');
      await store.writeSetting(Setting.reminderEnabled, '1');
      await store.writeSetting(Setting.reminderMinutes, '390');
    });
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    const reminder = MethodChannel('vn.biblereminder/reminder');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(reminder, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(reminder, null),
    );

    await tester.runAsync(() => createAppController(store).load());

    expect(calls.map((call) => call.method), contains('schedule'));
    final arguments = calls.firstWhere((call) => call.method == 'schedule');
    expect(arguments.arguments, containsPair('hour', 6));
    expect(arguments.arguments, containsPair('minute', 30));
    expect(arguments.arguments, containsPair('package', 'com.reader'));
    expect(arguments.arguments, containsPair('goalMinutes', 20));
  });
}
