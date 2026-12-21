import 'dart:async';
import 'dart:convert';

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Kept in Denial's settings, so the tint comes back after a restart.
const nightEnabled = SwitchOption('denial_night_mode.enabled');

/// The desktop grade that was in use before night mode tinted the screen.
const _savedGrade = TextOption('denial_night_mode.saved_grade');

/// The scalar and per-channel grade controls deniald accepts.
const _scalarKeys = <String>[
  'exposure',
  'contrast',
  'saturation',
  'vibrance',
  'temperature',
  'tint',
];
const _vectorKeys = <String>['lift', 'gamma', 'gain'];

const _neutralGrade = <String, Object>{
  'exposure': 0.0,
  'contrast': 0.0,
  'saturation': 0.0,
  'vibrance': 0.0,
  'temperature': 0.0,
  'tint': 0.0,
  'lift': <double>[0.0, 0.0, 0.0],
  'gamma': <double>[0.0, 0.0, 0.0],
  'gain': <double>[0.0, 0.0, 0.0],
};

/// A grade that is not quite zero, so deniald keeps a desktop look loaded.
/// Gaining or losing the desktop look rebuilds every output pool; keeping a
/// look present means switching night mode never rebuilds them.
const _offGrade = <String, Object>{
  'exposure': 0.000001,
  'contrast': 0.0,
  'saturation': 0.0,
  'vibrance': 0.0,
  'temperature': 0.0,
  'tint': 0.0,
  'lift': <double>[0.0, 0.0, 0.0],
  'gamma': <double>[0.0, 0.0, 0.0],
  'gain': <double>[0.0, 0.0, 0.0],
};

/// A warm, dimmed white balance for night use: less blue in the highlights
/// and midtones, a touch less green, and a slightly darker picture. It stays
/// in deniald's matrix and curves stages, so it costs no extra 3D table.
const _nightGrade = <String, Object>{
  'exposure': -0.18,
  'contrast': 0.02,
  'saturation': -0.08,
  'vibrance': 0.0,
  'temperature': 0.85,
  'tint': 0.02,
  'lift': <double>[0.015, 0.0, -0.01],
  'gamma': <double>[0.0, 0.0, 0.0],
  'gain': <double>[0.0, -0.02, -0.22],
};

/// Whether night mode is on. The compositor's desktop color grade does the
/// tinting; this controller keeps it in step with the saved switch.
final nightModeProvider = NotifierProvider<NightModeController, bool>(
  NightModeController.new,
);

final class NightModeController extends Notifier<bool> {
  bool? _desired;
  bool _handled = true;
  bool _running = false;

  @override
  bool build() {
    final enabled = nightEnabled.read(ref.read(shellSettingsProvider));
    // Nothing has been applied by this controller yet. Starting with the
    // switch already on (after a restart) therefore still reconciles the
    // screen with the night grade.
    _handled = false;
    ref.listen(shellSettingsProvider.select(nightEnabled.read), (_, next) {
      if (state != next) state = next;
      _schedule(next);
    });
    if (enabled) _schedule(true);
    return enabled;
  }

  void toggle() {
    final next = !state;
    state = next;
    _save(nightEnabled, next);
    _schedule(next);
  }

  /// One compositor request at a time; only the newest switch waits.
  void _schedule(bool enabled) {
    _desired = enabled;
    if (_running || _desired == _handled) return;
    _running = true;
    unawaited(_drain());
  }

  Future<void> _drain() async {
    try {
      while (_desired != _handled) {
        final want = _desired!;
        _handled = want;
        final ok = await _apply(want);
        if (!ok && ref.mounted) {
          // Keep the switch honest if deniald refused the grade.
          final fallback = !want;
          _desired = fallback;
          _handled = fallback;
          state = fallback;
          _save(nightEnabled, fallback);
        }
      }
    } finally {
      _running = false;
    }
    if (ref.mounted && _desired != null && _desired != _handled) {
      _schedule(_desired!);
    }
  }

  Future<bool> _apply(bool enable) async {
    final bridge = ref.read(denialBridgeProvider);
    final Map<String, Object?> current;
    try {
      current = await bridge.readColorGrade();
    } on Object catch (error) {
      debugPrint('denial_night_mode: reading color grade failed: $error');
      return false;
    }
    if (!ref.mounted) return true;

    final grade = _normalizeGrade(current['grade']);
    if (enable) {
      if (_sameGrade(grade, _nightGrade)) return true;
      final saved = _savedGrade.read(ref.read(shellSettingsProvider));
      if (saved.isEmpty) {
        // Remember the user's own desktop look before tinting over it. On a
        // restart with an existing saved look, keep that original. A neutral
        // grade becomes _offGrade so the desktop look stays present.
        final base = _sameGrade(grade, _neutralGrade) ? _offGrade : grade;
        _save(_savedGrade, jsonEncode(base));
      }
      try {
        await bridge.writeColorGrade(grade: _nightGrade, save: true);
        return true;
      } on Object catch (error) {
        debugPrint('denial_night_mode: enabling night mode failed: $error');
        return false;
      }
    }

    // Restore whatever desktop grade was in use before night mode. Even if a
    // slider such as the shade's saturation bar moved in the meantime, its
    // saved value is the desktop look the user had before the tint.
    final saved = _savedGrade.read(ref.read(shellSettingsProvider));
    var restore = saved.isEmpty ? _offGrade : _decodeGrade(saved);
    if (_sameGrade(restore, _neutralGrade)) {
      // Never clear the desktop look: going from a look to none rebuilds the
      // output pools, and that rebuild can fail when CMA is tight.
      restore = _offGrade;
    }
    try {
      await bridge.writeColorGrade(grade: restore, save: true);
    } on Object catch (error) {
      debugPrint('denial_night_mode: disabling night mode failed: $error');
      return false;
    }
    if (saved.isNotEmpty) {
      _save(_savedGrade, '');
    }
    return true;
  }

  /// Notifier refs are not widget refs, so save plugin options through the
  /// settings controller directly.
  void _save(PluginOption<Object> option, Object value) =>
      ref.read(shellSettingsProvider.notifier).setPluginOption(option.id, value);
}

Map<String, Object> _normalizeGrade(Object? raw) {
  final map = raw is Map ? raw : const <Object?, Object?>{};
  return <String, Object>{
    for (final key in _scalarKeys)
      key: switch (map[key]) {
        final num value => value.toDouble(),
        _ => 0.0,
      },
    for (final key in _vectorKeys)
      key: switch (map[key]) {
        final List<Object?> channels when channels.length == 3 => <double>[
          for (final value in channels) value is num ? value.toDouble() : 0.0,
        ],
        _ => <double>[0.0, 0.0, 0.0],
      },
  };
}

Map<String, Object> _decodeGrade(String saved) {
  if (saved.isEmpty) return _offGrade;
  try {
    return _normalizeGrade(jsonDecode(saved));
  } on FormatException {
    return _offGrade;
  }
}

bool _sameGrade(Map<String, Object> a, Map<String, Object> b) {
  const epsilon = 1e-3;
  for (final key in _scalarKeys) {
    final left = a[key]! as double;
    final right = b[key]! as double;
    if ((left - right).abs() > epsilon) return false;
  }
  for (final key in _vectorKeys) {
    final left = a[key]! as List<double>;
    final right = b[key]! as List<double>;
    for (var channel = 0; channel < 3; channel++) {
      if ((left[channel] - right[channel]).abs() > epsilon) return false;
    }
  }
  return true;
}
