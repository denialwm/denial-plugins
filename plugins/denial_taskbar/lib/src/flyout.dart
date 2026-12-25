import 'package:denial_flutter_sdk/popups.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A taskbar flyout drawn by the shell's popup host, above application windows.
///
/// The taskbar lives in the `desktopControls` plane, below windows, so a flyout
/// in the taskbar's own overlay was covered by any window over that spot. The
/// popup host also owns input routing, focus, Escape and outside-tap dismissal.
/// The flyout follows its button through [link], whatever the shell scale.
/// The popup host sits outside the desktop planes, so the flyout brings the
/// services scope and a full-scene [Overlay] (for tray menus) along.
class TaskbarFlyout {
  TaskbarFlyout(this.debugLabel);

  final String debugLabel;
  final LayerLink link = LayerLink();
  ShellPopupHandle? _handle;

  /// Watches the popup host, so the caller rebuilds when the flyout closes.
  bool isOpen(WidgetRef ref) {
    final handle = _handle;
    if (handle == null) return false;
    return ref
        .watch(shellPopupControllerProvider)
        .any((popup) => popup.id == handle.id && !popup.closing);
  }

  /// Opens the flyout with its [followerAnchor] on the button's [targetAnchor],
  /// [gap] logical pixels above it.
  void show(
    WidgetRef ref, {
    required ShellServices services,
    required Alignment targetAnchor,
    required Alignment followerAnchor,
    required Widget Function(BuildContext context, VoidCallback close) builder,
    double gap = 8,
  }) {
    _handle = ref
        .read(shellPopupControllerProvider.notifier)
        .show(
          debugLabel: debugLabel,
          barrierColor: const Color(0x00000000),
          builder: (context, handle) => ShellServicesScope(
            services: services,
            child: Overlay(
              initialEntries: [
                OverlayEntry(
                  builder: (context) => Stack(
                    children: [
                      CompositedTransformFollower(
                        link: link,
                        showWhenUnlinked: false,
                        targetAnchor: targetAnchor,
                        followerAnchor: followerAnchor,
                        offset: Offset(0, -gap),
                        child: builder(context, handle.close),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  }

  void close() {
    _handle?.close();
    _handle = null;
  }
}
