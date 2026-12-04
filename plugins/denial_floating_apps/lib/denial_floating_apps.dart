@Plugin()
library;

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/window_rules.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _apps = TextOption(
  'denial_floating_apps.apps',
  initial: 'org.gnome.Calculator, org.pulseaudio.pavucontrol',
);

@Provides(ShellSettingsPage)
final class FloatingAppsSettings implements ShellSettingsPage {
  const FloatingAppsSettings();

  @override
  String get id => 'denial_floating_apps.settings';

  @override
  String title(BuildContext context) => 'Floating apps';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(
      _apps,
      label: 'Apps',
      description: 'Application ids, separated by commas',
    ),
  ];
}

@Provides(ShellWindowRules)
final class FloatingAppsRules implements ShellWindowRules {
  const FloatingAppsRules();

  @override
  List<WindowRule> watch(WidgetRef ref) => [
    for (final app in _apps.watch(ref).split(','))
      if (app.trim() case final appId when appId.isNotEmpty)
        WindowRule(appId: appId, floating: true, position: Alignment.center),
  ];
}
