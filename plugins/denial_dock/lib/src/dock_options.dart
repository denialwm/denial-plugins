/// The dock's options and the geometry they imply.
library;

import 'dart:math' as math;

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart' show ShellSettings;

/// Side of one dock icon, before magnification.
const dockIconSize = SliderOption(
  'denial_dock.iconSize',
  initial: 44,
  min: 32,
  max: 52,
  step: 2,
  unit: 'px',
);

/// Whether the icon under the pointer and its neighbours grow.
const dockMagnify = SwitchOption('denial_dock.magnify', initial: true);

/// How large the icon under the pointer grows.
const dockMagnifyAmount = SliderOption(
  'denial_dock.magnifyAmount',
  initial: 1.7,
  min: 1.0,
  max: 2.2,
  step: 0.05,
);

/// Whether the dock stays off screen until the pointer reaches the bottom
/// edge. The dock never reserves work area, so an auto-hidden dock leaves the
/// whole output to windows.
const dockAutoHide = SwitchOption('denial_dock.autoHide', initial: true);

/// Application ids kept in the dock whether or not they are running.
const dockPinnedApps = TextOption('denial_dock.pinnedApps');

/// Whether windows of one application share a single icon.
const dockGroupWindows = SwitchOption(
  'denial_dock.groupWindows',
  initial: true,
);

/// Which workspaces the dock lists windows from.
const dockWorkspaceScope = ChoiceOption(
  'denial_dock.workspaceScope',
  initial: dockWorkspaceCurrent,
);

/// The order the user dragged the icons into, as application ids. Anything
/// missing from it keeps the dock's own order behind the listed ones.
const dockOrder = TextOption('denial_dock.order');

/// [dockWorkspaceScope] value: only the workspace the output shows.
const dockWorkspaceCurrent = 'current';

/// [dockWorkspaceScope] value: every workspace on the output.
const dockWorkspaceAll = 'all';

/// Dock geometry. The pill keeps one height whatever the pointer does: icons
/// paint outside it instead of resizing it.
abstract final class DockMetrics {
  /// Gap between two icons.
  static const double iconGap = 8;

  /// Space between an icon and its running indicator.
  static const double indicatorGap = 3;

  /// Side of the running indicator dot.
  static const double indicatorSize = 5;

  /// Padding between the pill's edge and its contents.
  static const double pillPadding = 6;

  /// Space kept between the pill and the bottom of the output.
  static const double bottomMargin = 10;

  /// Radius of the glass pill.
  static const double pillRadius = 26;

  /// Height of the strip along the bottom edge that reveals an auto-hidden
  /// dock.
  static const double hotZone = 4;

  /// Room for the label that names the hovered icon.
  static const double labelHeight = 24;

  /// Space between the pill and the label above it.
  static const double labelGap = 6;

  /// Width of the menu a right click opens.
  static const double menuWidth = 208;

  /// Width of the menu when it lists the windows behind an icon.
  static const double menuListWidth = 248;

  /// How tall the list of windows may grow before it scrolls.
  static const double menuListMaxHeight = 216;

  /// Space between the menu and the top of the pill.
  static const double menuGap = 8;

  /// Height of the pill at rest. Magnification leaves it untouched.
  static double pillHeightFor(double iconSize) =>
      iconSize + indicatorGap + indicatorSize + pillPadding * 2;

  /// Height of the pill the current options ask for.
  static double pillHeight(ShellSettings settings) =>
      pillHeightFor(dockIconSize.read(settings));

  /// How far above an icon's own bottom edge the label sits: clear of the
  /// pill and of the magnified icon, whichever is higher.
  static double labelLiftFor({
    required double iconSize,
    required double magnification,
  }) {
    final iconTop = iconSize * magnification + indicatorGap + indicatorSize;
    final pillTop = pillHeightFor(iconSize) - pillPadding;
    return math.max(iconTop, pillTop) + labelGap;
  }

  /// Height the surface is given: the pill plus the room a magnified icon and
  /// its label need above it.
  static double stripHeight(ShellSettings settings) {
    final iconSize = dockIconSize.read(settings);
    final magnification = DockMetrics.magnification(settings);
    final grown = math.max(0.0, iconSize * magnification - iconSize);
    return bottomMargin +
        pillHeightFor(iconSize) +
        grown +
        labelGap +
        labelHeight;
  }

  /// The magnification in effect, 1 when it is off.
  static double magnification(ShellSettings settings) =>
      dockMagnify.read(settings) ? dockMagnifyAmount.read(settings) : 1;
}
