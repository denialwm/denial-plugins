import 'dart:io';

import 'package:flutter/widgets.dart';

/// Lights the system drives itself.
const _system = ['backlight', 'charging', 'flash', 'kbd', 'lcd', 'torch'];

/// The device's own colour lights that the shell may write. With [lit] they
/// already glow from an earlier session, and go dark when the glow ends.
Future<List<Light>> findLights({required bool lit}) async {
  final lights = <Light>[];
  final leds = Directory('/sys/class/leds');
  if (!await leds.exists()) return lights;
  await for (final led in leds.list()) {
    final function = led.path.split('/').last.split(':').last;
    if (_system.any(function.startsWith)) continue;
    try {
      final intensity = File('${led.path}/multi_intensity');
      await (await intensity.open(mode: FileMode.writeOnlyAppend)).close();
      final channels = await File('${led.path}/multi_index').readAsString();
      final max = await File('${led.path}/max_brightness').readAsString();
      lights.add(
        Light._(
          intensity,
          File('${led.path}/brightness'),
          channels.trim().split(' '),
          int.parse(max.trim()),
          startsDark: lit,
        ),
      );
    } on FileSystemException {
      // Not a colour light, or not ours to write.
    }
  }
  return lights;
}

final class Light {
  Light._(
    this._intensity,
    this._brightness,
    this._channels,
    this._max, {
    required bool startsDark,
  }) : _before = startsDark ? (null, '0') : null;

  final File _intensity;
  final File _brightness;
  final List<String> _channels;
  final int _max;

  /// Colour and brightness from before the glow; null while it is not ours.
  (String?, String)? _before;
  Color? _shown;

  Future<void> show(Color color) async {
    if (color == _shown) return;
    try {
      _before ??= (
        await _intensity.readAsString(),
        await _brightness.readAsString(),
      );
      await _intensity.writeAsString(
        [
          for (final channel in _channels)
            (_max *
                    switch (channel) {
                      'red' => color.r,
                      'green' => color.g,
                      'blue' => color.b,
                      _ => 0,
                    })
                .round(),
        ].join(' '),
      );
      await _brightness.writeAsString('$_max');
      _shown = color;
    } on FileSystemException catch (error) {
      debugPrint('denial_heat_glow: $error');
    }
  }

  Future<void> restore() async {
    final before = _before;
    if (before == null) return;
    try {
      final (color, brightness) = before;
      if (color != null) await _intensity.writeAsString(color);
      await _brightness.writeAsString(brightness);
      _before = _shown = null;
    } on FileSystemException catch (error) {
      debugPrint('denial_heat_glow: $error');
    }
  }
}
