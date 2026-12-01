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
  }) => _channel.invokeMethod<void>('schedule', {
    'hour': minutesOfDay ~/ 60,
    'minute': minutesOfDay % 60,
    'package': package,
    'goalMinutes': goalMinutes,
    'offsetSeconds': offset.inSeconds,
  });

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');

  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;
}
