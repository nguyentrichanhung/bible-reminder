import 'package:material_ui/material_ui.dart';

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Chưa có bài đăng', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('Trang chung chưa có bài đăng trong phiên bản này.'),
    ],
  );
}
