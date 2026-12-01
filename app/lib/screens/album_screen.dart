import 'package:material_ui/material_ui.dart';

import '../domain/album.dart';

class AlbumScreen extends StatelessWidget {
  const AlbumScreen({
    super.key,
    required this.album,
    this.hasError = false,
    this.appleReportOnly = false,
  });
  final Album? album;
  final bool hasError;
  final bool appleReportOnly;

  @override
  Widget build(BuildContext context) {
    if (hasError) return const Center(child: Text('Không thể tải bộ tranh.'));
    final state = album;
    if (state == null) return const Center(child: Text('Đang tải bộ tranh.'));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Đã hoàn tất ${state.completedCount}/3 tranh'),
        Text(
          appleReportOnly
              ? 'Bộ tranh không thể tích lũy phút trên iPhone vì số liệu chỉ có trong báo cáo Apple Screen Time.'
              : state.nextThresholdMinutes == null
              ? 'Đã mở tất cả các mảnh.'
              : 'Mốc tiếp theo: ${state.nextThresholdMinutes} phút',
        ),
        for (final picture in state.pictures) ...[
          const SizedBox(height: 24),
          Text(
            picture.picture.title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text('Đã mở ${picture.revealedCount}/3 mảnh'),
          const SizedBox(height: 8),
          Semantics(
            label:
                '${picture.picture.title}: đã mở ${picture.revealedCount}/3 mảnh',
            child: AspectRatio(
              aspectRatio: 2,
              child: CustomPaint(painter: _PicturePainter(picture)),
            ),
          ),
        ],
      ],
    );
  }
}

class _PicturePainter extends CustomPainter {
  _PicturePainter(this.state);
  final PictureState state;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, ink);
    // Structural compositions await licensed illustrations; replace the art within these piece boundaries.
    for (final piece in state.revealedPieces) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(size.width * piece / 3, 0, size.width / 3, size.height),
      );
      canvas.save();
      canvas.scale(size.width / 300, size.height / 150);
      final path = Path();
      switch (state.picture.id) {
        case 'seed':
          path.moveTo(0, 118);
          path.quadraticBezierTo(150, 98, 300, 118);
          path.moveTo(150, 110);
          path.quadraticBezierTo(145, 65, 150, 35);
          path.moveTo(150, 72);
          path.quadraticBezierTo(105, 70, 105, 42);
          path.quadraticBezierTo(145, 45, 150, 72);
          path.moveTo(150, 58);
          path.quadraticBezierTo(185, 25, 200, 30);
          path.quadraticBezierTo(195, 60, 150, 58);
        case 'sea':
          for (var y = 85.0; y <= 125; y += 20) {
            path.moveTo(0, y);
            for (var x = 0.0; x < 300; x += 40) {
              path.quadraticBezierTo(x + 20, y - 14, x + 40, y);
            }
          }
          path.moveTo(70, 70);
          path.lineTo(125, 30);
          path.lineTo(170, 70);
          path.lineTo(230, 40);
          canvas.drawCircle(const Offset(230, 40), 15, ink);
        case 'valley':
          path.moveTo(0, 100);
          path.quadraticBezierTo(75, 20, 150, 100);
          path.quadraticBezierTo(225, 30, 300, 95);
          path.moveTo(0, 125);
          path.quadraticBezierTo(150, 90, 300, 125);
          canvas.drawCircle(const Offset(150, 35), 17, ink);
      }
      canvas.drawPath(path, ink);
      canvas.restore();
      canvas.restore();
    }
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(
        Offset(size.width * i / 3, 0),
        Offset(size.width * i / 3, size.height),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PicturePainter oldDelegate) =>
      oldDelegate.state != state;
}
