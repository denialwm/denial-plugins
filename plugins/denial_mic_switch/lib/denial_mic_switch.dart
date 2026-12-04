@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

@Provides(ShellQuickTile)
final class MicSwitchTile implements ShellQuickTile {
  const MicSwitchTile();

  @override
  String get id => 'denial_mic_switch.tile';

  @override
  QuickTileState? watch(BuildContext context, WidgetRef ref) {
    final microphones = ref.watch(microphonesProvider);
    if (microphones == null || microphones.devices.isEmpty) return null;
    // Muting silences the selected microphone only.
    final silent = microphones.muted
        ? microphones.devices.where((device) => device.active).firstOrNull?.id
        : null;
    final apps = {
      for (final app in microphones.recordings)
        if (app.deviceId != silent) app.name,
    };
    return QuickTileState(
      icon: microphones.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
      title: 'Microphone',
      subtitle: switch (microphones.muted) {
        _ when apps.isNotEmpty => apps.join(', '),
        true => 'Muted',
        false => 'Not in use',
      },
      active: !microphones.muted,
    );
  }

  @override
  void activate(WidgetRef ref) {
    final microphones = ref.read(microphonesProvider);
    if (microphones == null) return;
    ref.read(microphonesProvider.notifier).setMuted(!microphones.muted);
  }
}
