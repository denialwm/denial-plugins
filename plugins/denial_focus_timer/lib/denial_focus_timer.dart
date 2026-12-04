@Plugin()
library;

import 'package:denial_flutter_sdk/dashboard.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/focus.dart';

const _minutes = SliderOption(
  'denial_focus_timer.minutes',
  initial: 25,
  min: 5,
  max: 90,
  step: 5,
  unit: ' min',
);

void _toggle(WidgetRef ref) {
  final minutes = _minutes.read(ref.read(shellSettingsProvider)).round();
  ref.read(focusProvider.notifier).toggle(Duration(minutes: minutes));
}

String _status(WidgetRef ref) => switch (watchMinutesLeft(ref)) {
  final left? => '$left min left',
  null => '${_minutes.watch(ref).round()} min',
};

@Provides(ShellSettingsPage)
final class FocusSettings implements ShellSettingsPage {
  const FocusSettings();

  @override
  String get id => 'denial_focus_timer.settings';

  @override
  String title(BuildContext context) => 'Focus timer';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(_minutes, label: 'Length'),
  ];
}

@Provides(ShellQuickTile)
final class FocusTile implements ShellQuickTile {
  const FocusTile();

  @override
  String get id => 'denial_focus_timer.tile';

  @override
  QuickTileState watch(BuildContext context, WidgetRef ref) => QuickTileState(
    icon: Icons.timer_rounded,
    title: 'Focus',
    subtitle: _status(ref),
    active: ref.watch(focusProvider) != null,
  );

  @override
  void activate(WidgetRef ref) => _toggle(ref);
}

@Provides(ShellDashboardCard)
final class FocusCard implements ShellDashboardCard {
  const FocusCard();

  @override
  String get id => 'denial_focus_timer.card';

  @override
  Widget build(BuildContext context) => const _Card();
}

class _Card extends ConsumerWidget {
  const _Card();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(focusProvider) != null;
    final colors = context.shellColors;
    return Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _toggle(ref),
          child: Row(
            children: [
              Icon(
                running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                color: context.shellTheme.accentPalette.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Focus',
                  style: ShellText.base.copyWith(color: colors.panelText),
                ),
              ),
              Text(
                _status(ref),
                style: ShellText.base.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
