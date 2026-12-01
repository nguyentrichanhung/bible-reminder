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
  int _tab = 0;
  bool _editing = false;
  bool _savingEdit = false;
  bool _choosingApp = false;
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      _savingEdit = false;
    }
    if (mounted) setState(() => _editing = false);
  }

  /// A failed write keeps the app picker up so a choice can be tried again.
  Future<void> _saveReader(AppController controller, ReaderApp app) async {
    if (_savingApp) return;
    _savingApp = true;
    try {
      await controller.setReader(app.package, app.label);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(S.cantSave)));
      }
      return;
    } finally {
      _savingApp = false;
    }
    if (mounted) setState(() => _choosingApp = false);
  }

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
    if (_choosingApp) {
      return Scaffold(
        appBar: AppBar(title: const Text(S.readingApp)),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ReaderPicker(
              loadApps: listReaderApps,
              selected: controller.readerPackage,
              onDone: (app) => _saveReader(controller, app),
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
          onChooseApp: () => setState(() => _choosingApp = true),
          onOpenPainting: () => setState(() => _tab = 2),
        ),
        1 => JournalScreen(
          anchor: controller.anchor ?? DateTime.now(),
          days: controller.days,
          reportingOffset: controller.reportingOffset,
        ),
        2 => AlbumScreen(
          album: controller.album,
          appleReportOnly: !controller.isAndroid,
        ),
        _ => const CommunityScreen(),
      },
      bottomNavigationBar: NavigationBar(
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
    );
  }
}
