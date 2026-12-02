import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app_controller.dart';
import 'community/community_auth.dart';
import 'community/community_config.dart';
import 'community/community_controller.dart';
import 'community/supabase_community_api.dart';
import 'community/unavailable_on_5xx_client.dart';
import 'data/local_store.dart';
import 'data/reminder_channel.dart';
import 'data/usage_source_factory.dart';
import 'screens/album_screen.dart';
import 'screens/community_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/painting_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/start_screen.dart';
import 'screens/today_screen.dart';
import 'ui/editorial_theme.dart';
import 'ui/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = CommunityConfig.fromEnvironment();
  final community = await initCommunity(config)
      ? createCommunityController(config)
      : null;
  await startApp(LocalStore.open, community: community);
}

/// The real Community wiring, built once Supabase is up.
CommunityController createCommunityController(CommunityConfig config) {
  final client = Supabase.instance.client;
  return CommunityController(
    api: SupabaseCommunityApi((fn, params) => client.rpc(fn, params: params)),
    auth: SupabaseCommunityAuth(client, config, defaultTargetPlatform),
  );
}

/// Starts Community. False when this build has no settings or the server could
/// not be reached, in which case the rest of the app runs offline.
Future<bool> initCommunity(CommunityConfig config) async {
  if (!config.isConfigured) return false;
  try {
    await Supabase.initialize(
      url: config.url,
      publishableKey: config.anonKey,
      httpClient: UnavailableOn5xxClient(),
    );
    return true;
  } catch (error) {
    // Community is optional: a failed start leaves it off.
    debugPrint('Community is unavailable: $error');
    return false;
  }
}

Future<void> startApp(
  Future<LocalStore> Function() openStore, {
  CommunityController? community,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final LocalStore store;
  try {
    store = await openStore();
  } catch (_) {
    runApp(
      MaterialApp(
        title: 'Bible Reminder',
        theme: editorialTheme,
        home: const Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(S.cantOpenData),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  final app = MyApp(
    controller: createAppController(store),
    community: community,
  );
  runApp(app);
}

/// Starts Community the first time its tab opens. A failure must never stop
/// the app from working, so it is only logged. A first-page failure already
/// becomes the unavailable state.
void startCommunity(CommunityController community) {
  unawaited(
    community.start().catchError((Object error) {
      debugPrint('Community is unavailable: $error');
    }),
  );
}

/// The production wiring: one controller per app launch, with the real
/// platform channels.
AppController createAppController(LocalStore store) => AppController(
  store: store,
  sourceFor: (readerPackage) => createUsageSource(
    platform: defaultTargetPlatform,
    readerPackage: readerPackage,
  ),
  reminder: ReminderChannel(),
);

class MyApp extends StatefulWidget {
  MyApp({super.key, required this.controller, CommunityController? community})
    : community = community ?? CommunityController.unconfigured();
  final AppController controller;
  final CommunityController community;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    widget.controller.load();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return MaterialApp(
      title: 'Bible Reminder',
      theme: editorialTheme,
      navigatorKey: _navigator,
      home: !controller.loaded && !controller.loadFailed
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : controller.loadFailed
          ? const Scaffold(body: Center(child: Text(S.cantOpenData)))
          : _content(controller),
    );
  }

  void _push(Widget page) => _navigator.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => page),
  );

  void _openPainting(AppController controller) {
    final album = controller.album;
    final current = album?.current;
    if (album == null || current == null) return;
    _navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => PaintingScreen(state: current, album: album),
      ),
    );
  }

  Widget _content(AppController controller) {
    final goal = controller.goal;
    if (goal == null || !controller.onboardingDone) {
      return StartScreen(controller: controller);
    }
    return Scaffold(
      body: switch (_tab) {
        0 => TodayScreen(
          controller: controller,
          community: widget.community,
          onEditGoal: () => _push(GoalEditScreen(controller: controller)),
          onSettings: () {
            // Settings › Community loads only for a person who already has a
            // session, so opening Settings without one makes no network call
            // (R21).
            if (widget.community.hasSession) startCommunity(widget.community);
            _push(
              SettingsScreen(
                controller: controller,
                community: widget.community,
              ),
            );
          },
          onChooseApp: () => _push(ReaderEditScreen(controller: controller)),
          onOpenPainting: () => _openPainting(controller),
        ),
        1 => JournalScreen(
          anchor: controller.anchor ?? DateTime.now(),
          days: controller.days,
          goalMinutes: controller.goal?.minutes ?? 0,
          reportingOffset: controller.reportingOffset,
        ),
        2 => AlbumScreen(controller: controller, community: widget.community),
        _ => CommunityScreen(controller: widget.community),
      },
      // Four labels do not fit 320dp at 2.0 text, so the bar keeps its own
      // scale; the screen behind it still follows the system setting.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.0,
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) {
            // Community is the one tab that talks to the server, so it starts
            // when the tab first opens (R16).
            if (index == 3) startCommunity(widget.community);
            setState(() => _tab = index);
          },
          destinations: [
            for (final (index, label) in S.tabs.indexed)
              NavigationDestination(
                icon: Icon(
                  const [
                    Icons.today_outlined,
                    Icons.book_outlined,
                    Icons.image_outlined,
                    Icons.people_outline,
                  ][index],
                ),
                label: label,
              ),
          ],
        ),
      ),
    );
  }
}
