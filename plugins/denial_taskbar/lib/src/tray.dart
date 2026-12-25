import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'flyout.dart';
import 'neutral_color.dart';

/// First three tray icons stay in the panel. Overflow retains native menus.
class TaskbarTray extends ConsumerStatefulWidget {
  const TaskbarTray({required this.monitorId, super.key});
  final int monitorId;
  @override
  ConsumerState<TaskbarTray> createState() => _TaskbarTrayState();
}

class _TaskbarTrayState extends ConsumerState<TaskbarTray> {
  // Temporary: expose the overflow popup for visual validation.
  static const _inlineCount = 0;
  final _flyout = TaskbarFlyout('Taskbar tray flyout');
  final _buttonFocus = FocusNode(debugLabel: 'Tray overflow toggle');
  final _orderedIds = <String>[];

  void _close() => _flyout.close();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ShellSurfacePresentation.visibleOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !ShellSurfacePresentation.visibleOf(context)) _close();
      });
    }
  }

  @override
  void dispose() {
    _close();
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    final ids = ref.watch(services.trayItemIds);
    final open = _flyout.isOpen(ref);
    // Status/attention changes must not shuffle icons between bar and popup.
    final live = ids.toSet();
    _orderedIds.removeWhere((id) => !live.contains(id));
    for (final id in ids) {
      if (!_orderedIds.contains(id)) _orderedIds.add(id);
    }
    final overflow = _orderedIds.skip(_inlineCount).toList(growable: false);
    ref.listen(services.trayItemIds, (_, next) {
      if (next.length <= _inlineCount) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              ref.read(services.trayItemIds).length <= _inlineCount) {
            _close();
          }
        });
      }
    });
    if (_orderedIds.isEmpty) return const SizedBox.shrink();
    final label = open
        ? MaterialLocalizations.of(context).closeButtonTooltip
        : MaterialLocalizations.of(context).moreButtonTooltip;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        services.buildSystemTray(
          context,
          horizontal: true,
          itemIds: _orderedIds.take(_inlineCount).toList(growable: false),
          foregroundColor: taskbarForeground(context),
        ),
        if (overflow.isNotEmpty) ...[
          const SizedBox(width: 4),
          CompositedTransformTarget(
            link: _flyout.link,
            child: Semantics(
              label: label,
              expanded: open,
              child: IconButton(
                focusNode: _buttonFocus,
                onPressed: () {
                  if (open) {
                    _close();
                  } else {
                    _flyout.show(
                      ref,
                      services: services,
                      targetAnchor: Alignment.topRight,
                      followerAnchor: Alignment.bottomRight,
                      builder: (context, close) =>
                          _buildFlyout(context, services),
                    );
                  }
                },
                icon: Icon(
                  open ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up,
                  color: taskbarForeground(context),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFlyout(BuildContext context, ShellServices services) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(context.shellTheme.panelRadius);
    return Consumer(
      builder: (context, ref, _) {
        // Live, so an item that appears or quits while open shows up here.
        final overflow = ref
            .watch(services.trayItemIds)
            .skip(_inlineCount)
            .toList(growable: false);
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 144, maxHeight: 240),
          child: ShellBackdropBlur(
            blur: context.shellTheme.effectivePanelOpacity < 1,
            separateChild: true,
            borderRadius: radius,
            child: Material(
              color: context.shellTheme.panelColor(colors.surfaceContainer),
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                side: BorderSide(color: colors.outlineVariant),
                borderRadius: radius,
              ),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: services.buildSystemTray(
                  context,
                  horizontal: true,
                  wrap: true,
                  itemIds: overflow,
                  foregroundColor: taskbarForeground(context),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
