import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/ui/strings.dart';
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
  testWidgets('first launch shows goal setup', (tester) async {
    final app = controller();
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp(controller: app));
      await app.load();
    });
    await tester.pumpAndSettle();
    expect(find.text('Thiết lập mục tiêu'), findsOneWidget);
    expect(find.text('Tiếp tục'), findsOneWidget);
  });
  testWidgets('saving the first goal completes onboarding and shows the shell', (
    tester,
  ) async {
    final app = controller();
    await tester.runAsync(() async {
      await tester.pumpWidget(MyApp(controller: app));
      await app.load();
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.enterText(find.byType(TextField), '20');
      await tester.tap(find.text('Tiếp tục'));
      // The save writes to a real store, so let its futures complete off the
      // fake-async zone.
      for (var waits = 0; waits < 100 && !app.onboardingDone; waits++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(app.onboardingDone, isTrue);
    expect(find.text('Mục tiêu: 20 phút'), findsOneWidget);
    expect(find.text(S.tabs.first), findsWidgets);
  });
}
