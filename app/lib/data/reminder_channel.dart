import 'package:flutter/services.dart';

/// The daily reminder alarm on Android. Callers may implement this class to
/// fake it in tests.
class ReminderChannel {
  ReminderChannel([this._channel = const MethodChannel('vn.biblereminder/reminder')]);

  final MethodChannel _channel;

  Future<void> schedule({
    required int minutesOfDay,
    String? package,
    required int goalMinutes,
    required Duration offset,
    DateTime? readerSince,
  }) => _channel.invokeMethod<void>('schedule', {
    'hour': minutesOfDay ~/ 60,
    'minute': minutesOfDay % 60,
    'package': package,
    'goalMinutes': goalMinutes,
    'offsetSeconds': offset.inSeconds,
    'readerSince': readerSince?.millisecondsSinceEpoch,
  });

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  /// R30: the stored credit for today, so the receiver compares the goal with
  /// the same merged value Today shows. Null means no stored row.
  Future<void> updateToday({required String dateKey, int? seconds}) =>
      _channel.invokeMethod<void>('updateToday', {
        'dateKey': dateKey,
        'seconds': seconds,
      });

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;
}
