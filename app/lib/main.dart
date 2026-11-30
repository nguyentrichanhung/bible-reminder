import 'package:material_ui/material_ui.dart';

import 'data/android_usage_source.dart';
import 'data/goal_store.dart';
import 'data/local_store.dart';
import 'domain/goal.dart';
import 'screens/goal_setup_screen.dart';
import 'ui/editorial_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LocalStore.open();
  runApp(
    MyApp(
      store: store,
      usageSource: AndroidUsageSource(
        readerPackage: const String.fromEnvironment('READER_PACKAGE'),
      ),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.store, this.usageSource});
  final GoalStore store;
  final AndroidUsageSource? usageSource;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late Future<Goal?> _initialGoal;
  Goal? _goal;
  bool _editing = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _initialGoal = widget.store.load();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bible Reminder',
    theme: editorialTheme,
    home: FutureBuilder<Goal?>(
      future: _initialGoal,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(child: Text('Không thể tải mục tiêu.')),
          );
        }
        final goal = _goal ?? snapshot.data;
        if (goal == null || _editing) {
          return GoalSetupScreen(
            initialGoal: goal,
            onSave: (value) async {
              await widget.store.save(value);
              if (mounted) {
                setState(() {
                  _goal = value;
                  _editing = false;
                });
              }
            },
            onCancel: goal == null
                ? null
                : () => setState(() => _editing = false),
          );
        }
        const labels = ['Hôm nay', 'Nhật ký', 'Bộ tranh', 'Trang chung'];
        const icons = [
          Icons.today_outlined,
          Icons.book_outlined,
          Icons.image_outlined,
          Icons.people_outline,
        ];
        return Scaffold(
          appBar: AppBar(title: Text(labels[_tab])),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${labels[_tab]} — sắp ra mắt'),
                if (_tab == 0)
                  TextButton(
                    onPressed: () => setState(() => _editing = true),
                    child: const Text('Sửa mục tiêu'),
                  ),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (index) => setState(() => _tab = index),
            destinations: [
              for (var i = 0; i < labels.length; i++)
                NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
            ],
          ),
        );
      },
    ),
  );
}
