@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/heat.dart';

@Provides(ShellQuickTile)
final class HeatGlowTile implements ShellQuickTile {
  const HeatGlowTile();

  @override
  String get id => 'denial_heat_glow.tile';

  @override
  QuickTileState? watch(BuildContext context, WidgetRef ref) {
    final heat = ref.watch(heatProvider);
    if (heat == null) return null;
    return QuickTileState(
      icon: Icons.local_fire_department_rounded,
      title: 'Heat glow',
      subtitle: heat.fanRpm == 0
          ? '${heat.celsius} °C'
          : '${heat.celsius} °C · ${heat.fanRpm} rpm',
      active: glowing.watch(ref),
    );
  }

  @override
  void activate(WidgetRef ref) =>
      glowing.save(ref, !glowing.read(ref.read(shellSettingsProvider)));
}
