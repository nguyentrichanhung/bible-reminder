import 'package:sqflite/sqflite.dart';

import '../domain/album.dart';
import '../domain/goal.dart';
import '../domain/milestones.dart';
import '../domain/usage.dart';
import 'goal_store.dart';

abstract final class Setting {
  static const readerPackage = 'reader_package';
  static const readerLabel = 'reader_label';
  static const readerSince = 'reader_since';
  static const reminderEnabled = 'reminder_enabled';
  static const reminderMinutes = 'reminder_minutes';
  static const installDate = 'install_date';
  static const onboardingDone = 'onboarding_done';
}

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
        version: 4,
        onDowngrade: (_, _, _) =>
            throw StateError('Unsupported database version'),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) await _createReportingOffset(db);
          if (oldVersion < 3) {
            await db.execute(
              'ALTER TABLE usage_days ADD COLUMN observed_at INTEGER',
            );
          }
          if (oldVersion < 4) await _createCombinedHistory(db);
        },
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE goal (id INTEGER PRIMARY KEY CHECK (id = 1), minutes INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE usage_days (local_date_key TEXT PRIMARY KEY, seconds INTEGER NOT NULL, observed_at INTEGER, goal_minutes INTEGER)',
          );
          await db.execute(
            'CREATE TABLE unlocked_pieces (piece_id TEXT PRIMARY KEY, unlocked_at INTEGER)',
          );
          await _createReportingOffset(db);
          await _createSettings(db);
          await _createMilestones(db);
          await _insertSetting(
            db,
            Setting.installDate,
            _dateKey(DateTime.now()),
          );
        },
      ),
    );
    return LocalStore._(db);
  }

  static Future<void> _createReportingOffset(Database db) => db.execute(
    'CREATE TABLE reporting_offset (id INTEGER PRIMARY KEY CHECK (id = 1), seconds INTEGER NOT NULL)',
  );

  static Future<void> _createSettings(Database db) => db.execute(
    'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );

  static Future<void> _createMilestones(Database db) => db.execute(
    'CREATE TABLE milestones (code TEXT PRIMARY KEY, achieved_at INTEGER NOT NULL, seen INTEGER NOT NULL DEFAULT 0)',
  );

  // SQLite on Android 7 is 3.9, so the v4 merge avoids UPSERT and window functions.
  static Future<void> _createCombinedHistory(Database db) async {
    await db.execute(
      'CREATE TABLE usage_days_v4 (local_date_key TEXT PRIMARY KEY, seconds INTEGER NOT NULL, observed_at INTEGER, goal_minutes INTEGER)',
    );
    await db.execute(
      'INSERT INTO usage_days_v4 (local_date_key, seconds, observed_at, goal_minutes) '
      'SELECT u.local_date_key, u.seconds, u.observed_at, NULL FROM usage_days u '
      'WHERE NOT EXISTS (SELECT 1 FROM usage_days o '
      'WHERE o.local_date_key = u.local_date_key '
      'AND (o.seconds > u.seconds OR (o.seconds = u.seconds AND o.rowid > u.rowid)))',
    );
    await db.execute('DROP TABLE usage_days');
    await db.execute('ALTER TABLE usage_days_v4 RENAME TO usage_days');
    await db.execute(
      'ALTER TABLE unlocked_pieces ADD COLUMN unlocked_at INTEGER',
    );
    await _createSettings(db);
    await _createMilestones(db);
    final installDate = await db.rawQuery(
      'SELECT MIN(local_date_key) AS first FROM usage_days',
    );
    await _insertSetting(
      db,
      Setting.installDate,
      (installDate.single['first'] as String?) ?? _dateKey(DateTime.now()),
    );
    final goals = await db.rawQuery('SELECT COUNT(*) AS count FROM goal');
    if ((goals.single['count'] as int) > 0) {
      await _insertSetting(db, Setting.onboardingDone, '0');
    }
  }

  static String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static Future<void> _insertSetting(
    DatabaseExecutor db,
    String key,
    String value,
  ) => db.insert('settings', {
    'key': key,
    'value': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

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

  Future<String?> readSetting(String key) async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> writeSetting(String key, String? value) async {
    if (value == null) {
      await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await _insertSetting(_db, key, value);
    }
  }

  // Returns the day as persisted; a non-measured day stores nothing and is returned unchanged.
  Future<UsageDay> upsertMeasuredDay(
    UsageDay day, {
    required int goalMinutes,
    required bool isToday,
    required DateTime now,
  }) async {
    if (day.status != UsageStatus.measured) return day;
    return _db.transaction((txn) async {
      final existing = await txn.query(
        'usage_days',
        where: 'local_date_key = ?',
        whereArgs: [day.localDateKey],
      );
      final stored = existing.isEmpty ? null : existing.single;
      final storedSeconds = stored?['seconds'] as int?;
      final takesNewValue =
          storedSeconds == null || day.seconds! >= storedSeconds;
      final seconds = takesNewValue ? day.seconds! : storedSeconds;
      final observedAt = takesNewValue
          ? (day.observedAt ?? now).millisecondsSinceEpoch
          : stored!['observed_at'] as int?;
      final storedGoal = isToday
          ? goalMinutes
          : (stored?['goal_minutes'] as int?) ?? goalMinutes;
      await txn.insert('usage_days', {
        'local_date_key': day.localDateKey,
        'seconds': seconds,
        'observed_at': observedAt,
        'goal_minutes': storedGoal,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _evaluateAlbum(txn, now);
      return UsageDay(
        localDateKey: day.localDateKey,
        status: UsageStatus.measured,
        seconds: seconds,
        observedAt: observedAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(observedAt, isUtc: true),
        goalMinutes: storedGoal,
      );
    });
  }

  Future<Album> readAlbum({DateTime? now}) => _db.transaction(
    (txn) => _evaluateAlbum(txn, now ?? DateTime.now().toUtc()),
  );

  Future<int> totalSeconds() async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(seconds), 0) AS total FROM usage_days',
    );
    return rows.single['total'] as int;
  }

  Future<int> goalDays() => _goalDays(_db);

  Future<int> _goalDays(DatabaseExecutor db) async {
    final goals = await db.query('goal', where: 'id = ?', whereArgs: [1]);
    final goal = goals.isEmpty ? null : Goal.parse('${goals.single['minutes']}');
    if (goal == null) return 0;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS days FROM usage_days '
      'WHERE seconds >= COALESCE(goal_minutes, ?) * 60',
      [goal.minutes],
    );
    return rows.single['days'] as int;
  }

  Future<List<Milestone>> readMilestones() async {
    final rows = await _db.query('milestones', orderBy: 'achieved_at, code');
    return [
      for (final row in rows)
        Milestone(
          row['code'] as String,
          DateTime.fromMillisecondsSinceEpoch(
            row['achieved_at'] as int,
            isUtc: true,
          ),
          (row['seen'] as int) != 0,
        ),
    ];
  }

  Future<void> markMilestonesSeen(Set<String> codes) async {
    for (final code in codes) {
      await _db.update(
        'milestones',
        {'seen': 1},
        where: 'code = ?',
        whereArgs: [code],
      );
    }
  }

  Future<Album> _evaluateAlbum(Transaction txn, DateTime now) async {
    final rows = await txn.rawQuery(
      'SELECT COALESCE(SUM(seconds), 0) AS total FROM usage_days',
    );
    final total = rows.single['total'] as int;
    final unlockedAt = <String, DateTime?>{};
    for (final row in await txn.query('unlocked_pieces')) {
      final at = row['unlocked_at'] as int?;
      unlockedAt[row['piece_id'] as String] = at == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);
    }
    // Migrated rows keep their stored value, including NULL; only new ids are dated.
    for (final id in Album.evaluate(total, unlockedAt).unlockedPieceIds) {
      if (unlockedAt.containsKey(id)) continue;
      await txn.insert('unlocked_pieces', {
        'piece_id': id,
        'unlocked_at': now.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      unlockedAt[id] = now;
    }
    final album = Album.evaluate(total, unlockedAt);
    // Achieved milestones are dated by the same clock as the piece dates and are never removed.
    for (final code in achievedCodes(
      album: album,
      goalDays: await _goalDays(txn),
    )) {
      await txn.insert('milestones', {
        'code': code,
        'achieved_at': now.millisecondsSinceEpoch,
        'seen': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    return album;
  }

  Future<List<UsageDay>> readDays(
    String fromDateKey,
    String untilDateKey,
  ) async {
    final currentGoal = (await loadGoal())?.minutes;
    final rows = await _db.query(
      'usage_days',
      where: 'local_date_key >= ? AND local_date_key < ?',
      whereArgs: [fromDateKey, untilDateKey],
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
        goalMinutes: (row['goal_minutes'] as int?) ?? currentGoal,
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
