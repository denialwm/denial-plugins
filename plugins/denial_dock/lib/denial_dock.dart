@Plugin()
library;

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_sdk/composition.dart';
import 'package:flutter/widgets.dart';

import 'src/dock.dart';
import 'src/dock_options.dart';

/// A floating dock on the bottom edge of every default output. It reserves no
/// work area, so windows may use the whole output; with auto-hide on the dock
/// stays off screen until the pointer reaches the bottom edge.
@Provides(ShellSurface)
final class DockSurface implements ShellSurface {
  const DockSurface();

  @override
  String get id => 'denial_dock.panel';

  /// Above application windows, like the platform dock it imitates.
  @override
  ShellSurfaceLayer get layer => ShellSurfaceLayer.aboveWindows;

  @override
  ShellSurfacePlacement? place(ShellSurfaceEnvironment environment) {
    if (!environment.defaultOutputSelected) return null;
    return ShellSurfacePlacement(
      fade: ShellSurfaceFade.custom,
      bounds: ShellSurfacePlacement.edgeBounds(
        environment.output.logicalRect,
        PanelEdge.bottom,
        DockMetrics.stripHeight(environment.settings),
      ),
      visible:
          !environment.locked &&
          !environment.wallpaperSelectorVisible &&
          !environment.overview &&
          (!environment.fullscreen || environment.desktopVisible),
    );
  }

  // The desktop rebuilds its surfaces whenever any environment field changes,
  // such as an overview toggle. The dock depends only on its output and
  // services, so an unchanged pair returns the same widget and Flutter skips
  // the whole dock subtree.
  static final _docks = <int, DenialDock>{};

  @override
  Widget build(BuildContext context, {required ShellSurfaceContext surface}) {
    final monitorId = surface.environment.output.monitorId;
    final dock = _docks[monitorId];
    if (dock != null && identical(dock.services, surface.services)) {
      return dock;
    }
    return _docks[monitorId] = DenialDock(
      monitorId: monitorId,
      services: surface.services,
    );
  }
}

@Provides(ShellSettingsPage)
final class DockSettingsPage implements ShellSettingsPage {
  const DockSettingsPage();

  @override
  String get id => 'denial_dock.settings';

  @override
  String title(BuildContext context) => 'Dock';

  @override
  List<SettingsRow> rows(BuildContext context) => const [
    SettingsRow(
      dockAutoHide,
      label: 'Auto-hide',
      description:
          'Hide the dock until the pointer reaches the bottom edge. The dock '
          'never reserves work area, so windows reach the bottom of the output',
    ),
    SettingsRow(
      dockIconSize,
      label: 'Icon size',
      description: 'Side of each dock icon',
    ),
    SettingsRow(
      dockMagnify,
      label: 'Magnify on hover',
      description: 'Grow the icon under the pointer and its neighbours',
    ),
    SettingsRow(
      dockMagnifyAmount,
      label: 'Magnification',
      description: 'How large the icon under the pointer grows',
    ),
    SettingsRow(
      dockGroupWindows,
      label: 'Group windows',
      description:
          'One icon per application. Turn off for one icon per open window',
    ),
    SettingsRow(
      dockWorkspaceScope,
      label: 'Windows from',
      description:
          'Show the windows of the workspace on screen, or of every workspace '
          'on the output',
      choices: {
        dockWorkspaceCurrent: 'This workspace',
        dockWorkspaceAll: 'All workspaces',
      },
    ),
    SettingsRow(
      dockPinnedApps,
      label: 'Pinned apps',
      description:
          'Application ids kept in the dock even when closed, separated by '
          'commas. Leave empty for running apps only. Drag icons in the dock '
          'to arrange them; drag a pinned icon out to unpin it',
    ),
  ];
}
