import 'dart:async';
import 'dart:io';

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lights.dart';

/// Kept in Denial's settings, so the glow comes back after a restart.
const glowing = SwitchOption('denial_heat_glow.glowing');

/// The chip's hottest CPU or GPU sensor, and the fan's speed, 0 at rest.
typedef Heat = ({int celsius, int fanRpm});

/// Null on a device without colour lights.
final heatProvider = NotifierProvider<HeatController, Heat?>(
  HeatController.new,
);

/// Reads the sensors while the tile is on screen or the lights glow, and never
/// while the screen is dark.
final class HeatController extends Notifier<Heat?> {
  static const _interval = Duration(seconds: 2);

  List<Light> _lights = const [];
  List<File> _sensors = const [];
  File? _fan;

  Timer? _timer;
  bool _busy = false;
  bool _listened = true;
  bool _screenOn = true;
  bool _glow = false;

  @override
  Heat? build() {
    final lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _screenOn =
            state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive;
        _update();
      },
    );
    ref.onCancel(() {
      _listened = false;
      _update();
    });
    ref.onResume(() {
      _listened = true;
      _update();
    });
    ref.onDispose(() {
      lifecycle.dispose();
      _timer?.cancel();
    });
    _glow = glowing.read(ref.read(shellSettingsProvider));
    ref.listen(shellSettingsProvider.select(glowing.read), (_, glow) {
      _glow = glow;
      _update();
    });
    unawaited(_find());
    return null;
  }

  Future<void> _find() async {
    _lights = await findLights(lit: _glow);
    if (_lights.isEmpty || !ref.mounted) return;
    _sensors = [
      await for (final zone in Directory('/sys/class/thermal').list())
        if (await _read(File('${zone.path}/type')) case final type?
            when type.startsWith('cpu') || type.startsWith('gpu'))
          File('${zone.path}/temp'),
    ];
    await for (final chip in Directory('/sys/class/hwmon').list()) {
      final fan = File('${chip.path}/fan1_input');
      if (await fan.exists()) _fan = fan;
    }
    if (ref.mounted) _update();
  }

  void _update() {
    if (_lights.isEmpty) return;
    if (_screenOn && (_listened || _glow)) {
      _timer ??= Timer.periodic(_interval, (_) => unawaited(_sample()));
    } else {
      _timer?.cancel();
      _timer = null;
    }
    unawaited(_sample());
  }

  Future<void> _sample() async {
    if (_busy) return;
    _busy = true;
    try {
      // Again when the glow or the screen changed while this one ran.
      bool glow;
      do {
        glow = _glow && _screenOn;
        if (!glow) {
          await Future.wait(_lights.map((light) => light.restore()));
        }
        if (_timer == null) continue;
        final heat = await _measure();
        if (!ref.mounted) return;
        if (_listened) state = heat;
        if (glow) {
          final color = heatColor(heat.celsius);
          await Future.wait(_lights.map((light) => light.show(color)));
        }
      } while (glow != (_glow && _screenOn));
    } finally {
      _busy = false;
    }
  }

  Future<Heat> _measure() async {
    final readings = await Future.wait(_sensors.map(_readNumber));
    final hottest = readings.fold(0, (a, b) => a > b ? a : b);
    final fan = _fan;
    return (
      celsius: (hottest / 1000).round(),
      fanRpm: fan == null ? 0 : await _readNumber(fan),
    );
  }
}

/// Blue at 30 °C, through green and yellow, to red at 70 °C.
Color heatColor(int celsius) {
  final heat = ((celsius - 30) / 40).clamp(0.0, 1.0);
  return HSVColor.fromAHSV(1, 220 * (1 - heat), 1, 1).toColor();
}

Future<int> _readNumber(File file) async =>
    int.tryParse(await _read(file) ?? '') ?? 0;

/// Null where the kernel has no value now, as for a sensor that sleeps.
Future<String?> _read(File file) async {
  try {
    return (await file.readAsString()).trim();
  } on FileSystemException {
    return null;
  }
}
