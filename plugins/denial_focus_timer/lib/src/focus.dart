import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When the running timer ends, or null.
final focusProvider = NotifierProvider<FocusTimer, DateTime?>(FocusTimer.new);

/// Counts down once a minute, and only where it is on screen.
int? watchMinutesLeft(WidgetRef ref) {
  final end = ref.watch(focusProvider);
  if (end == null) return null;
  ref.watch(clockProvider);
  final seconds = end.difference(DateTime.now()).inSeconds;
  return (seconds / 60).ceil().clamp(1, 90);
}

final class FocusTimer extends Notifier<DateTime?> {
  Timer? _timer;

  @override
  DateTime? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  void toggle(Duration length) {
    _timer?.cancel();
    if (state != null) {
      state = null;
      return;
    }
    state = DateTime.now().add(length);
    _timer = Timer(length, () {
      state = null;
      unawaited(_notify());
    });
  }

  Future<void> _notify() async {
    final bus = DBusClient.session();
    try {
      await bus.callMethod(
        destination: 'org.freedesktop.Notifications',
        path: DBusObjectPath('/org/freedesktop/Notifications'),
        interface: 'org.freedesktop.Notifications',
        name: 'Notify',
        values: [
          const DBusString('Focus timer'),
          const DBusUint32(0),
          const DBusString('alarm-symbolic'),
          const DBusString('Time for a break'),
          const DBusString(''),
          DBusArray.string(const []),
          DBusDict.stringVariant(const {}),
          const DBusInt32(-1),
        ],
      );
    } on Exception catch (error) {
      debugPrint('denial_focus_timer: $error');
    } finally {
      await bus.close();
    }
  }
}
