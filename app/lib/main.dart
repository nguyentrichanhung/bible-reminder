import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';

import 'app/app_controller.dart';
import 'data/device_apps.dart';
import 'data/local_store.dart';
import 'data/reminder_channel.dart';
import 'data/usage_source_factory.dart';
import 'domain/goal.dart';
import 'screens/album_screen.dart';
import 'screens/community_screen.dart';
import 'screens/journal_screen.dart';
import 'screens/painting_screen.dart';
import 'screens/start_screen.dart';
import 'screens/today_screen.dart';
import 'ui/editorial_theme.dart';
import 'ui/strings.dart';

Future<void> main() => startApp(LocalStore.open);

Future<void> startApp(Future<LocalStore> Function() openStore) async {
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
  runApp(MyApp(controller: createAppController(store)));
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
  const MyApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  int _tab = 0;
  bool _editing = false;
  bool _savingEdit = false;
  bool _savingApp = false;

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

  /// A failed write keeps the goal picker up so Save can be tried again.
  /// A second tap while the first write is in flight is dropped.
  Future<void> _saveEditedGoal(
    BuildContext context,
    AppController controller,
    Goal value,
  ) async {
    if (_savingEdit) return;
    _savingEdit = true;
    try {
      await controller.saveGoal(value);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      _savingEdit = false;
    }
    if (mounted) setState(() => _editing = false);
  }

  /// A failed write keeps the app picker up so a choice can be tried again;
  /// leaving the page with Back saves nothing.
  Future<void> _saveReader(
    BuildContext context,
    AppController controller,
    ReaderApp app,
  ) async {
    if (_savingApp) return;
    _savingApp = true;
    try {
      await controller.setReader(app.package, app.label);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      _savingApp = false;
    }
    if (context.mounted) Navigator.of(context).pop();
  }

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

  void _chooseApp(AppController controller) => _navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text(S.readingApp)),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ReaderPicker(
              loadApps: listReaderApps,
              selected: controller.readerPackage,
              onDone: (app) => _saveReader(context, controller, app),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content(AppController controller) {
    final goal = controller.goal;
    if (goal == null || !controller.onboardingDone) {
      return StartScreen(controller: controller);
    }
    if (_editing) {
      return Scaffold(
        appBar: AppBar(title: const Text(S.dailyGoal)),
        // The builder gives the error a context below the app's messenger.
        body: Builder(
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: GoalPicker(
                initial: goal.minutes,
                actionLabel: S.save,
                onDone: (value) => _saveEditedGoal(context, controller, value),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      body: switch (_tab) {
        0 => TodayScreen(
          controller: controller,
          onEditGoal: () => setState(() => _editing = true),
          onSettings: () {},
          onChooseApp: () => _chooseApp(controller),
          onOpenPainting: () => _openPainting(controller),
        ),
        1 => JournalScreen(
          anchor: controller.anchor ?? DateTime.now(),
          days: controller.days,
          goalMinutes: controller.goal?.minutes ?? 0,
          reportingOffset: controller.reportingOffset,
        ),
        2 => AlbumScreen(controller: controller),
        _ => const CommunityScreen(),
      },
      // Four labels do not fit 320dp at 2.0 text, so the bar keeps its own
      // scale; the screen behind it still follows the system setting.
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.0,
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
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
