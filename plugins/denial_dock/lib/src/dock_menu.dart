/// The menu a right click on a dock icon opens.
library;

import 'package:denial_flutter_sdk/effects.dart' show ShellBackdropBlur;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/widgets.dart';

import 'dock_options.dart' show DockMetrics;

/// One line of the dock's menu.
class DockMenuAction {
  const DockMenuAction({required this.label, required this.onTap});

  final String label;

  /// What the action does. A null callback draws the line disabled.
  final VoidCallback? onTap;
}

/// One window behind a grouped icon, listed so the user can pick it.
class DockMenuWindow {
  const DockMenuWindow({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;

  /// Whether this is the window the user is already looking at.
  final bool active;

  final VoidCallback onTap;
}

/// One row of the menu, before the windows and the actions become one list.
class _Item {
  const _Item({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.dot = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// Marks the row as the thing the user is looking at.
  final bool selected;

  /// Draws the marker column, so window rows line up with each other.
  final bool dot;
}

/// The menu itself: a glass card naming the application over the windows
/// behind its icon and the actions the dock offers for it.
class DockMenu extends StatefulWidget {
  const DockMenu({
    required this.title,
    required this.actions,
    required this.cursor,
    this.windows = const [],
    super.key,
  });

  final String title;

  /// The windows behind a grouped icon. Empty for an icon that stands for a
  /// single window or for an application that is not running.
  final List<DockMenuWindow> windows;

  final List<DockMenuAction> actions;

  /// The pointer the dock shows over something it can act on.
  final MouseCursor cursor;

  @override
  State<DockMenu> createState() => _DockMenuState();
}

class _DockMenuState extends State<DockMenu> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final radius = BorderRadius.circular(theme.scaledRadius(theme.panelRadius));
    final items = <_Item>[
      for (final window in widget.windows)
        _Item(
          label: window.label,
          onTap: window.onTap,
          selected: window.active,
          dot: true,
        ),
      for (final action in widget.actions)
        _Item(label: action.label, onTap: action.onTap),
    ];
    final windowCount = widget.windows.length;

    return ShellBackdropBlur(
      blur: theme.effectivePanelOpacity < 1,
      separateChild: true,
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.panelColor(colors.surfaceContainer),
          borderRadius: radius,
          border: Border.all(color: colors.hairline),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.22),
              blurRadius: 18,
              spreadRadius: -6,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.text.systemBarCaption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              if (windowCount > 0)
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: DockMetrics.menuListMaxHeight,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = 0; index < windowCount; index++)
                          _row(items[index], index),
                      ],
                    ),
                  ),
                ),
              if (windowCount > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: SizedBox(
                    height: 1,
                    child: ColoredBox(color: colors.hairline),
                  ),
                ),
              for (var index = windowCount; index < items.length; index++)
                _row(items[index], index),
            ],
          ),
        ),
      ),
    );
  }

  /// One line: a window to focus, or an action to take.
  Widget _row(_Item item, int index) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final enabled = item.onTap != null;
    final hovered = _hovered == index && enabled;
    return MouseRegion(
      cursor: enabled ? widget.cursor : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = index),
      onExit: (_) => setState(() {
        if (_hovered == index) _hovered = null;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: item.onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: hovered
                ? colors.surfaceContainerHighest.withValues(alpha: 0.55)
                : const Color(0x00000000),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                if (item.dot) ...[
                  SizedBox(
                    width: 6,
                    height: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: item.selected
                            ? theme.accent
                            : const Color(0x00000000),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.text.base.copyWith(
                      color: enabled ? colors.textPrimary : colors.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
