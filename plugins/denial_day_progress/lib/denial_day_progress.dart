@Plugin()
library;

import 'package:denial_flutter_sdk/lock_screen.dart';
import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _period = ChoiceOption('denial_day_progress.period', initial: 'day');

@Provides(ShellSettingsPage)
final class DayProgressSettings implements ShellSettingsPage {
  const DayProgressSettings();

  @override
  String get id => 'denial_day_progress.settings';

  @override
  String title(BuildContext context) => 'Day progress';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(
      _period,
      label: 'Show',
      choices: {'day': 'Day', 'week': 'Week', 'year': 'Year'},
    ),
  ];
}

@Provides(ShellLockWidget)
final class DayProgressWidget implements ShellLockWidget {
  const DayProgressWidget();

  @override
  String get id => 'denial_day_progress.lock';

  /// The middle of a phone's lower edge belongs to the fingerprint mark.
  @override
  Alignment? alignment({required bool phone}) =>
      phone ? Alignment.bottomLeft : Alignment.bottomCenter;

  @override
  Widget build(BuildContext context) => const _Progress();
}

class _Progress extends ConsumerWidget {
  const _Progress();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).value ?? DateTime.now();
    final period = _period.watch(ref);
    final (start, end) = switch (period) {
      'week' => (
        DateTime(now.year, now.month, now.day - now.weekday + 1),
        DateTime(now.year, now.month, now.day - now.weekday + 8),
      ),
      'year' => (DateTime(now.year), DateTime(now.year + 1)),
      _ => (
        DateTime(now.year, now.month, now.day),
        DateTime(now.year, now.month, now.day + 1),
      ),
    };
    final passed =
        now.difference(start).inMinutes / end.difference(start).inMinutes;
    const color = ShellMediaColors.lightForeground;
    return SizedBox(
      width: 120,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${(passed * 100).floor()} % of the $period',
            style: ShellText.base.copyWith(color: color, fontSize: 13),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: ColoredBox(
              color: color.withValues(alpha: 0.25),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: passed,
                child: SizedBox(height: 4, child: ColoredBox(color: color)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
