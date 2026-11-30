import 'package:bible_reminder/domain/album.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('development thresholds and cumulative pieces', () {
    expect(Album.evaluate(899, {}).unlockedPieceIds, isEmpty);
    expect(Album.evaluate(900, {}).pictures.first.revealedCount, 1);
    expect(Album.evaluate(2700, {}).pictures.first.revealedCount, 3);
    expect(Album.evaluate(10800, {}).completedCount, 3);
    expect(Album.evaluate(899, {}).nextThresholdMinutes, 15);
  });
  test('evaluation is idempotent and never removes prior pieces', () {
    final first = Album.evaluate(2700, {});
    expect(
      Album.evaluate(2700, first.unlockedPieceIds).unlockedPieceIds,
      first.unlockedPieceIds,
    );
    expect(
      Album.evaluate(0, first.unlockedPieceIds).unlockedPieceIds,
      first.unlockedPieceIds,
    );
  });
}
