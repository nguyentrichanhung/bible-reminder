import 'package:bible_reminder/domain/album.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('12 paintings in 4 sets with stable first ids', () {
    expect(albumPictures.map((p) => p.id).take(3), ['seed', 'sea', 'valley']);
    expect(albumPictures, hasLength(12));
    expect(paintingSets.map((s) => s.pictures.length), everyElement(3));
  });
  test('sets and paintings carry their titles and assets', () {
    expect(paintingSets.map((s) => (s.id, s.title)), [
      ('peace', 'From Seed to Peace'),
      ('light', 'Light for the Path'),
      ('rivers', 'Rivers and Roots'),
      ('wings', 'Wings and Mountains'),
    ]);
    expect(albumPictures.map((p) => p.title).skip(3).take(3), [
      'The Lamp',
      'Morning Mercies',
      'City on a Hill',
    ]);
    for (final picture in albumPictures) {
      expect(setOf(picture).pictures, contains(picture));
      expect(picture.asset, 'assets/paintings/${picture.id}.svg');
      expect(picture.pieceId(0), '${picture.id}-1');
      expect(picture.verse, isNot(contains('  ')));
      expect(picture.verse, isNot(endsWith(' ')));
      expect(picture.reference, isNotEmpty);
    }
    expect(
      albumPictures[1].verse,
      '“Peace! Be still!” The wind ceased, and there was a great calm.',
    );
  });
  test('thresholds strictly increase and end at 2700', () {
    final thresholds = [
      for (final picture in albumPictures) ...picture.thresholds,
    ];
    expect(thresholds, hasLength(36));
    for (var i = 1; i < thresholds.length; i++) {
      expect(thresholds[i], greaterThan(thresholds[i - 1]));
    }
    expect(thresholds.last, 2700);
  });
  test('pieces open by total minutes and are never revoked', () {
    final album = Album.evaluate(61 * 60, {'sea-1': null});
    expect(album.pictures.first.complete, isTrue);
    expect(album.unlockedPieceIds, contains('sea-1'));
    expect(album.nextThresholdMinutes, 120);
    expect(album.minutesToNextPiece, 59);
    expect(album.current!.picture.id, 'sea');
    final spent = {for (final id in album.unlockedPieceIds) id: null};
    expect(Album.evaluate(0, spent).unlockedPieceIds, album.unlockedPieceIds);
  });
  test('all complete', () {
    final album = Album.evaluate(2700 * 60, {});
    expect(album.nextThresholdMinutes, isNull);
    expect(album.minutesToNextPiece, isNull);
    expect(album.completedCount, 12);
    expect(album.current, isNull);
    expect(album.totalSeconds, 2700 * 60);
  });
  test('completedAt is the last piece date', () {
    final d1 = DateTime.utc(2026, 11, 28);
    final d2 = DateTime.utc(2026, 11, 29);
    final d3 = DateTime.utc(2026, 11, 30);
    final complete = Album.evaluate(2700 * 60, {
      'seed-1': d1,
      'seed-2': d2,
      'seed-3': d3,
    });
    expect(complete.pictures.first.completedAt, d3);
    final missing = Album.evaluate(2700 * 60, {'seed-1': d1, 'seed-2': d2});
    expect(missing.pictures.first.completedAt, isNull);
  });
}
