import 'package:sqflite/sqflite.dart';

import '../domain/album.dart';
import '../domain/goal.dart';
import '../domain/usage.dart';
import 'goal_store.dart';

class LocalStore implements GoalStore {
  LocalStore._(this._db);
  final Database _db;

  static Future<LocalStore> open({
    DatabaseFactory? databaseFactory,
    String? path,
  }) async {
    final factory = databaseFactory ?? databaseFactorySqflitePlugin;
    final dbPath =
        path ?? '${await factory.getDatabasesPath()}/bible_reminder.db';
    final db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 3,
        onDowngrade: (_, __, ___) =>
            throw StateError('Unsupported database version'),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) await _createReportingOffset(db);
          // Leave old dates and values untouched; a fresh same-key upsert can replace them.
          if (oldVersion < 3) {
            await db.execute(
              'ALTER TABLE usage_days ADD COLUMN observed_at INTEGER',
            );
          }
        },
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE goal (id INTEGER PRIMARY KEY CHECK (id = 1), minutes INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE usage_days (source_key TEXT NOT NULL, local_date_key TEXT NOT NULL, seconds INTEGER NOT NULL, observed_at INTEGER, PRIMARY KEY (source_key, local_date_key))',
          );
          await db.execute(
            'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY)',
          );
          await _createReportingOffset(db);
        },
      ),
    );
    return LocalStore._(db);
  }

  static Future<void> _createReportingOffset(Database db) => db.execute(
    'CREATE TABLE reporting_offset (id INTEGER PRIMARY KEY CHECK (id = 1), seconds INTEGER NOT NULL)',
  );

  // Capture a fixed offset once: it does not follow travel or DST, and old rows are not rebucketed.
  Future<Duration> reportingOffset(Duration deviceOffset) =>
      _db.transaction((txn) async {
        await txn.insert('reporting_offset', {
          'id': 1,
          'seconds': deviceOffset.inSeconds,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final rows = await txn.query('reporting_offset');
        return Duration(seconds: rows.single['seconds'] as int);
      });

  Future<void> close() => _db.close();
  @override
  Future<Goal?> load() => loadGoal();
  @override
  Future<void> save(Goal goal) => saveGoal(goal);
  Future<Goal?> loadGoal() async {
    final rows = await _db.query('goal', where: 'id = ?', whereArgs: [1]);
    return rows.isEmpty ? null : Goal.parse('${rows.single['minutes']}');
  }

  Future<void> saveGoal(Goal goal) async {
    await _db.insert('goal', {
      'id': 1,
      'minutes': goal.minutes,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> upsertMeasuredDay(String sourceKey, UsageDay day) async {
    if (day.status != UsageStatus.measured) return;
    await _db.transaction((txn) async {
      await txn.insert('usage_days', {
        'source_key': sourceKey,
        'local_date_key': day.localDateKey,
        'seconds': day.seconds,
        'observed_at': day.observedAt?.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _evaluateAlbum(txn, sourceKey);
    });
  }

  Future<Album> readAlbum(String sourceKey) =>
      _db.transaction((txn) => _evaluateAlbum(txn, sourceKey));

  Future<Album> _evaluateAlbum(Transaction txn, String sourceKey) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(seconds), 0) AS total FROM usage_days WHERE source_key = ?',
      [sourceKey],
    );
    final existing = (await txn.query('unlocked_pieces'))
        .map((row) => row['piece_id'] as String)
        .toSet();
    final album = Album.evaluate(rows.single['total'] as int, existing);
    for (final id in album.unlockedPieceIds.difference(existing)) {
      await txn.insert('unlocked_pieces', {
        'piece_id': id,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    return album;
  }

  Future<List<UsageDay>> readDays(
    String sourceKey,
    String fromDateKey,
    String untilDateKey,
  ) async {
    final rows = await _db.query(
      'usage_days',
      where: 'source_key = ? AND local_date_key >= ? AND local_date_key < ?',
      whereArgs: [sourceKey, fromDateKey, untilDateKey],
      orderBy: 'local_date_key',
    );
    return rows.map((row) {
      final observedAt = row['observed_at'] as int?;
      return UsageDay(
        localDateKey: row['local_date_key'] as String,
        status: UsageStatus.measured,
        seconds: row['seconds'] as int,
        observedAt: observedAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(observedAt, isUtc: true),
      );
    }).toList();
  }

  Future<Set<String>> readUnlockedPieces() async =>
      (await _db.query('unlocked_pieces'))
          .map((row) => row['piece_id'] as String)
          .toSet();
  Future<void> unlockPieces(Set<String> pieceIds) async {
    await _db.transaction((txn) async {
      for (final id in pieceIds) {
        await txn.insert('unlocked_pieces', {
          'piece_id': id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }
}
