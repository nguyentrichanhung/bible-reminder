class PaintingSet {
  const PaintingSet(this.id, this.title, this.pictures);
  final String id;
  final String title;
  final List<AlbumPicture> pictures;
}

class AlbumPicture {
  const AlbumPicture(
    this.id,
    this.title,
    this.verse,
    this.reference,
    this.thresholds,
  );
  final String id;
  final String title;
  final String verse;
  final String reference;
  final List<int> thresholds;

  String get asset => 'assets/paintings/$id.svg';
  String pieceId(int index) => '$id-${index + 1}';
}

// Release campaign: 12 paintings in 4 sets, three pieces each, cumulative minutes.
const paintingSets = <PaintingSet>[
  PaintingSet('peace', 'From Seed to Peace', [
    AlbumPicture(
      'seed',
      'The Seed',
      'For the earth bears fruit: first the blade, then the ear, then the '
          'full grain in the ear.',
      'Mark 4:28',
      [15, 30, 60],
    ),
    AlbumPicture(
      'sea',
      'Through the Storm',
      '“Peace! Be still!” The wind ceased, and there was a great calm.',
      'Mark 4:39',
      [90, 120, 150],
    ),
    AlbumPicture(
      'valley',
      'Green Pastures',
      'He makes me lie down in green pastures. He leads me beside still '
          'waters.',
      'Psalm 23:2',
      [180, 210, 240],
    ),
  ]),
  PaintingSet('light', 'Light for the Path', [
    AlbumPicture(
      'lamp',
      'The Lamp',
      'Your word is a lamp to my feet, and a light for my path.',
      'Psalm 119:105',
      [300, 360, 420],
    ),
    AlbumPicture(
      'morning',
      'Morning Mercies',
      'They are new every morning. Great is your faithfulness.',
      'Lamentations 3:23',
      [480, 540, 600],
    ),
    AlbumPicture(
      'city',
      'City on a Hill',
      'You are the light of the world. A city located on a hill can’t be '
          'hidden.',
      'Matthew 5:14',
      [660, 720, 780],
    ),
  ]),
  PaintingSet('rivers', 'Rivers and Roots', [
    AlbumPicture(
      'tree',
      'The Tree by the Stream',
      'He will be like a tree planted by the streams of water, that produces '
          'its fruit in its season, whose leaf also does not wither.',
      'Psalm 1:3',
      [870, 960, 1050],
    ),
    AlbumPicture(
      'well',
      'The Well',
      'The water that I will give him will become in him a well of water '
          'springing up to eternal life.',
      'John 4:14',
      [1140, 1230, 1320],
    ),
    AlbumPicture(
      'vine',
      'The Vine',
      'I am the vine. You are the branches.',
      'John 15:5',
      [1410, 1500, 1590],
    ),
  ]),
  PaintingSet('wings', 'Wings and Mountains', [
    AlbumPicture(
      'eagle',
      'On Eagles’ Wings',
      'They will mount up with wings like eagles. They will run, and not be '
          'weary. They will walk, and not faint.',
      'Isaiah 40:31',
      [1710, 1830, 1950],
    ),
    AlbumPicture(
      'sparrow',
      'The Sparrows',
      'Therefore don’t be afraid. You are of more value than many sparrows.',
      'Matthew 10:31',
      [2070, 2190, 2310],
    ),
    AlbumPicture(
      'hills',
      'The Hills',
      'I will lift up my eyes to the hills. Where does my help come from? '
          'My help comes from Yahweh, who made heaven and earth.',
      'Psalm 121:1–2',
      [2430, 2550, 2700],
    ),
  ]),
];

List<AlbumPicture> get albumPictures => [
  for (final set in paintingSets) ...set.pictures,
];

PaintingSet setOf(AlbumPicture picture) =>
    paintingSets.firstWhere((set) => set.pictures.contains(picture));

class PictureState {
  const PictureState(this.picture, this.revealedPieces, this.completedAt);
  final AlbumPicture picture;
  final Set<int> revealedPieces;
  final DateTime? completedAt;
  int get revealedCount => revealedPieces.length;
  bool get complete => revealedCount == picture.thresholds.length;
}

class Album {
  const Album._(
    this.pictures,
    this.unlockedPieceIds,
    this.totalSeconds,
    this.nextThresholdMinutes,
  );
  final List<PictureState> pictures;
  final Set<String> unlockedPieceIds;
  final int totalSeconds;
  final int? nextThresholdMinutes;
  int get completedCount => pictures.where((p) => p.complete).length;
  int? get minutesToNextPiece => nextThresholdMinutes == null
      ? null
      : nextThresholdMinutes! - totalSeconds ~/ 60;

  PictureState? get current {
    for (final picture in pictures) {
      if (!picture.complete) return picture;
    }
    return null;
  }

  static Album evaluate(
    int measuredSeconds,
    Map<String, DateTime?> unlockedAt,
  ) {
    final unlocked = <String>{...unlockedAt.keys};
    final states = <PictureState>[];
    int? next;
    for (final picture in albumPictures) {
      final pieces = <int>{};
      for (var i = 0; i < picture.thresholds.length; i++) {
        final id = picture.pieceId(i);
        if (measuredSeconds >= picture.thresholds[i] * 60) unlocked.add(id);
        if (unlocked.contains(id)) {
          pieces.add(i);
        } else {
          next ??= picture.thresholds[i];
        }
      }
      states.add(
        PictureState(picture, pieces, _completedAt(picture, unlockedAt)),
      );
    }
    return Album._(states, unlocked, measuredSeconds, next);
  }

  // A painting is dated only when every one of its pieces has a stored date.
  static DateTime? _completedAt(
    AlbumPicture picture,
    Map<String, DateTime?> unlockedAt,
  ) {
    DateTime? latest;
    for (var i = 0; i < picture.thresholds.length; i++) {
      final date = unlockedAt[picture.pieceId(i)];
      if (date == null) return null;
      if (latest == null || date.isAfter(latest)) latest = date;
    }
    return latest;
  }
}
