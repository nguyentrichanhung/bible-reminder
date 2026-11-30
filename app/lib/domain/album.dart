class AlbumPicture {
  const AlbumPicture(this.id, this.name, this.thresholds);
  final String id;
  final String name;
  final List<int> thresholds;

  String pieceId(int index) => '$id-${index + 1}';
}

// Development thresholds in cumulative minutes; replace with release values before shipping.
const albumPictures = <AlbumPicture>[
  AlbumPicture('seed', 'Hạt giống', [15, 30, 45]),
  AlbumPicture('sea', 'Qua cơn bão', [60, 75, 90]),
  AlbumPicture('valley', 'Đồng cỏ xanh', [120, 150, 180]),
];

class PictureState {
  const PictureState(this.picture, this.revealedPieces);
  final AlbumPicture picture;
  final Set<int> revealedPieces;
  int get revealedCount => revealedPieces.length;
}

class Album {
  const Album._(
    this.pictures,
    this.unlockedPieceIds,
    this.nextThresholdMinutes,
  );
  final List<PictureState> pictures;
  final Set<String> unlockedPieceIds;
  final int? nextThresholdMinutes;
  int get completedCount => pictures.where((p) => p.revealedCount == 3).length;

  static Album evaluate(int measuredSeconds, Set<String> unlockedPieceIds) {
    final unlocked = <String>{...unlockedPieceIds};
    for (final picture in albumPictures) {
      for (var i = 0; i < picture.thresholds.length; i++) {
        if (measuredSeconds >= picture.thresholds[i] * 60) {
          unlocked.add(picture.pieceId(i));
        }
      }
    }
    int? next;
    final states = <PictureState>[];
    for (final picture in albumPictures) {
      final pieces = <int>{};
      for (var i = 0; i < picture.thresholds.length; i++) {
        if (unlocked.contains(picture.pieceId(i))) {
          pieces.add(i);
        } else {
          next ??= picture.thresholds[i];
        }
      }
      states.add(PictureState(picture, pieces));
    }
    return Album._(states, unlocked, next);
  }
}
