@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/night_mode.dart';

@Provides(ShellQuickTile)
final class NightModeTile implements ShellQuickTile {
  const NightModeTile();

  @override
  String get id => 'denial_night_mode.tile';

  @override
  QuickTileState? watch(BuildContext context, WidgetRef ref) {
    final active = ref.watch(nightModeProvider);
    return QuickTileState(
      icon: active ? Icons.dark_mode_rounded : Icons.dark_mode_outlined,
      title: 'Night mode',
      subtitle: active ? 'Warm tint' : 'Off',
      active: active,
    );
  }

  @override
  void activate(WidgetRef ref) => ref.read(nightModeProvider.notifier).toggle();
}
