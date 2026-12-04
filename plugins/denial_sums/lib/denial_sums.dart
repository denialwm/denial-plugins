@Plugin()
library;

import 'package:denial_flutter_sdk/launcher.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/sum.dart';

@Provides(ShellLauncherSource)
final class SumSource implements ShellLauncherSource {
  const SumSource();

  @override
  String get id => 'denial_sums.source';

  @override
  List<LauncherResult> search(String query) {
    final answer = answerTo(query);
    if (answer == null) return const [];
    return [
      LauncherResult(
        id: 'answer',
        name: '= $answer',
        buildIcon: (context) => Icon(
          Icons.calculate_rounded,
          size: 46,
          color: context.shellTheme.accentPalette.primary,
        ),
        onActivate: () => Clipboard.setData(ClipboardData(text: answer)),
      ),
    ];
  }
}
