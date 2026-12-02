import 'dart:io';

import 'package:bible_reminder/app/app_controller.dart';
import 'package:bible_reminder/community/community_controller.dart';
import 'package:bible_reminder/community/session_flag.dart';
import 'package:bible_reminder/data/local_store.dart';
import 'package:bible_reminder/data/usage_source.dart';
import 'package:bible_reminder/domain/goal.dart';
import 'package:bible_reminder/domain/usage.dart';
import 'package:bible_reminder/main.dart';
import 'package:bible_reminder/ui/strings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes/fake_community.dart';

class _UnavailableSource implements UsageSource {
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
  late FakeCommunityApi api;
  late FakeCommunityAuth auth;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    store = await LocalStore.open(
      databaseFactory: databaseFactoryFfi,
      path: '${dir.path}/test.db',
    );
    api = FakeCommunityApi();
    auth = FakeCommunityAuth();
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  AppController app() => AppController(
    store: store,
    sourceFor: (_) => _UnavailableSource(),
    platform: TargetPlatform.android,
  );

  CommunityController community() {
    final controller = CommunityController(api: api, auth: auth);
    addTearDown(controller.dispose);
    return controller;
  }

  /// A real store is read and written here, so every pump runs off the fake
  /// async zone.
  Future<void> pumpApp(WidgetTester tester, MyApp app) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(app);
      await app.controller.load();
    });
    await tester.pumpAndSettle();
  }

  testWidgets('MyApp exposes the injected community controller', (
    tester,
  ) async {
    final communityController = community();
    await pumpApp(
      tester,
      MyApp(controller: app(), community: communityController),
    );

    final widget = tester.widget<MyApp>(find.byType(MyApp));
    expect(widget.community, same(communityController));
  });

  testWidgets('MyApp without a controller falls back to unconfigured', (
    tester,
  ) async {
    await pumpApp(tester, MyApp(controller: app()));

    final widget = tester.widget<MyApp>(find.byType(MyApp));
    expect(widget.community.state, CommunityState.unconfigured);
  });

  testWidgets('the feed is not read until the Community tab opens', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveGoal(Goal.parse('15')!);
      await store.writeSetting(Setting.onboardingDone, '1');
    });
    final communityController = community();
    await pumpApp(
      tester,
      MyApp(controller: app(), community: communityController),
    );

    expect(api.count('feed'), 0);
    expect(communityController.state, CommunityState.loading);

    await tester.tap(find.text(S.tabs[3]));
    await tester.pumpAndSettle();

    expect(api.count('feed'), 1);
    expect(communityController.state, CommunityState.signedOut);
  });

  testWidgets('Settings without a stored session starts no Community', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveGoal(Goal.parse('15')!);
      await store.writeSetting(Setting.onboardingDone, '1');
    });
    final communityController = CommunityController.lazy(
      () async => (api, auth),
      session: SessionFlag(value: false),
    );
    addTearDown(communityController.dispose);
    await pumpApp(
      tester,
      MyApp(controller: app(), community: communityController),
    );

    await tester.tap(find.bySemanticsLabel(S.settings));
    await tester.pumpAndSettle();

    // No SDK, no call: the person never joined on this phone.
    expect(api.calls, isEmpty);
    expect(communityController.state, CommunityState.loading);
  });

  testWidgets('Settings with a stored session starts Community', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await store.saveGoal(Goal.parse('15')!);
      await store.writeSetting(Setting.onboardingDone, '1');
    });
    final communityController = CommunityController.lazy(
      () async => (api, auth),
      session: SessionFlag(value: true),
    );
    addTearDown(communityController.dispose);
    await pumpApp(
      tester,
      MyApp(controller: app(), community: communityController),
    );

    await tester.tap(find.bySemanticsLabel(S.settings));
    await tester.pumpAndSettle();

    expect(api.count('feed'), 1);
  });

  test('a throwing first page leaves Community unavailable', () async {
    final controller = community();
    api.errors['feed'] = StateError('no server');

    startCommunity(controller);
    await pumpEventQueue();

    expect(api.count('feed'), 1);
    expect(controller.state, CommunityState.unavailable);
  });
}
