import 'dart:async';
import 'dart:math' as math;

import 'package:denial_flutter_sdk/effects.dart' show ShellBackdropBlur;
import 'package:denial_flutter_sdk/input.dart'
    show ShellInputRegion, ShellKeyboardPolicy, ShellPointerPolicy;
import 'package:denial_flutter_sdk/models.dart' show DenialWindow;
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/settings.dart' show shellSettingsProvider;
import 'package:denial_flutter_sdk/shell.dart' show userAppWindowsProvider;
import 'package:denial_flutter_sdk/state.dart' show shellControllerProvider;
import 'package:denial_flutter_sdk/surfaces.dart' show ShellSurfacePresentation;
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dock_menu.dart';
import 'dock_options.dart';
import 'dock_order.dart';

/// One window the dock shows, with what the dock worked out about it.
class _DockWindow {
  const _DockWindow({
    required this.window,
    required this.active,
    required this.onActiveWorkspace,
  });

  final DenialWindow window;

  /// Whether this window holds the focus on screen.
  final bool active;

  /// Whether the window sits on the workspace the output is showing.
  final bool onActiveWorkspace;

  int get id => window.objectId;
  String get appId => window.appId;
  bool get minimized => window.minimized;
  bool get pinned => window.pinned;
  bool get wantsAttention => window.wantsAttention;

  /// What the window calls itself; the application id stands in for a window
  /// that has not named itself yet.
  String get title => window.title.isEmpty ? window.appId : window.title;
}

/// One application in the dock: what launches it and which windows it has.
class _DockEntry {
  const _DockEntry({
    required this.key,
    required this.appId,
    required this.name,
    required this.launchId,
    this.windows = const [],
    this.pinToken,
  });

  /// Identity of this icon inside the dock.
  final String key;

  /// Identity used for the icon.
  final String appId;

  /// Name the user reads and the accessibility tree announces.
  final String name;

  /// Identity the host launches; the catalog's persistent launch identity.
  final String? launchId;

  final List<_DockWindow> windows;

  /// The pinned-list entry that keeps this icon in the dock, if any.
  final String? pinToken;

  bool get pinned => pinToken != null;
  bool get running => windows.isNotEmpty;
  bool get active => windows.any((window) => window.active);
  bool get wantsAttention => windows.any((window) => window.wantsAttention);

  /// Whether any of the windows is on the workspace on screen.
  bool get onActiveWorkspace =>
      windows.any((window) => window.onActiveWorkspace);

  /// What the label above the icon says: the window the user is looking at
  /// when there is one, the application name otherwise.
  String get label {
    for (final window in windows) {
      if (window.active && window.title.isNotEmpty) return window.title;
    }
    if (windows.length == 1) return windows.first.title;
    return name;
  }
}

/// The dock itself. Icons of running and pinned applications, magnified under
/// the pointer, named by a label after a short hover and answering a right
/// click with a menu.
class DenialDock extends ConsumerStatefulWidget {
  const DenialDock({
    required this.monitorId,
    required this.services,
    super.key,
  });

  final int monitorId;
  final ShellServices services;

  @override
  ConsumerState<DenialDock> createState() => _DenialDockState();
}

class _DenialDockState extends ConsumerState<DenialDock> {
  /// Index of the icon under the pointer, if any.
  int? _hovered;

  /// Index of the icon whose name is on screen, if any.
  int? _labelIndex;

  /// Whether an auto-hidden dock is on screen.
  bool _revealed = false;

  /// Whether the pointer is inside the dock's own region.
  bool _pointerInside = false;

  /// The dock's box, to place the menu over the icon that asked for it.
  final _dockKey = GlobalKey();

  /// The menu a right click opened, if any, and where the click landed in the
  /// dock's own coordinates.
  final _menuPortal = OverlayPortalController();
  String? _menuKey;
  Offset? _menuPointer;

  /// The icon the user is dragging to another place, the slot it would land
  /// in, and where the pointer is on screen while the drag lasts.
  String? _dragKey;
  int? _dragIndex;
  Offset? _dragGlobal;

  /// Whether the pointer has left the dock while dragging, which lets a pinned
  /// icon go when the user drops it.
  bool _dragOutside = false;

  /// One key per icon, so a drag can measure the icons it moves between.
  final _iconKeys = <String, GlobalKey>{};

  /// The entries the last build worked out, and the icons as that build drew
  /// them. A drag measures against the drawn ones while the pointer moves.
  List<_DockEntry> _entries = const [];
  List<_DockEntry> _shown = const [];

  Timer? _labelTimer;
  Timer? _hideTimer;

  /// Which neighbours follow a hovered icon, and how far.
  static const List<double> _falloff = [1, 0.55, 0.22];

  /// How long the pointer rests on an icon before its name appears.
  static const Duration _labelDelay = Duration(milliseconds: 550);

  /// How long the pointer may be away from the dock before it hides again.
  static const Duration _hideDelay = Duration(milliseconds: 420);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A menu belongs to a surface the user can see; hide it with the surface.
    if (_menuKey != null && !ShellSurfacePresentation.visibleOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeMenu();
      });
    }
  }

  @override
  void dispose() {
    _labelTimer?.cancel();
    _hideTimer?.cancel();
    super.dispose();
  }

  bool get _autoHide => dockAutoHide.read(ref.read(shellSettingsProvider));

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    final iconSize = dockIconSize.watch(ref);
    final magnification = dockMagnify.watch(ref)
        ? dockMagnifyAmount.watch(ref)
        : 1.0;
    final autoHide = dockAutoHide.watch(ref);
    final pinned = dockPinnedApps.watch(ref);
    final order = dockOrder.watch(ref);
    final group = dockGroupWindows.watch(ref);
    final allWorkspaces = dockWorkspaceScope.watch(ref) == dockWorkspaceAll;
    final catalog = ref.watch(services.applications);
    final workspace = ref.watch(services.workspace(widget.monitorId));
    final desktopVisible = ref.watch(services.desktopVisible);
    final foreground = ref.watch(
      shellControllerProvider.select((state) => state.foregroundObjectId),
    );
    final windows = <_DockWindow>[
      for (final window in ref.watch(userAppWindowsProvider))
        if (window.monitorId == widget.monitorId &&
            _inScope(window, allWorkspaces, workspace.active))
          _DockWindow(
            window: window,
            active:
                !desktopVisible &&
                !window.minimized &&
                foreground == window.objectId,
            onActiveWorkspace: window.workspaceId == workspace.active,
          ),
    ];
    final entries = _entriesFor(catalog, windows, pinned, order, group);
    _entries = entries;

    // The icon the menu belongs to can go away while it is open: its window
    // closed, or it was unpinned.
    if (_menuKey != null && !entries.any((entry) => entry.key == _menuKey)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeMenu();
      });
    }

    if (entries.isEmpty) return const SizedBox.shrink();

    // A drag shows the icons as they would settle if it ended now, so the
    // dragged one pushes its neighbours aside instead of sliding over them.
    final shown = _preview(entries);
    _shown = shown;
    _iconKeys.removeWhere((key, _) => !shown.any((entry) => entry.key == key));

    final theme = context.shellTheme;
    final radius = BorderRadius.circular(
      theme.scaledRadius(DockMetrics.pillRadius),
    );
    // Motion.scaled follows the user's animation speed; reduced motion settles
    // at once.
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Motion.scaled(const Duration(milliseconds: 160));
    final revealed = !autoHide || _revealed;
    final labelLift = DockMetrics.labelLiftFor(
      iconSize: iconSize,
      magnification: magnification,
    );

    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _menuPortal,
      overlayChildBuilder: (context, layout) =>
          _buildMenu(context, layout, entries, iconSize),
      child: Stack(
        key: _dockKey,
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          // The dock reserves no work area, so an edge strip is what wakes an
          // auto-hidden dock. It is thin enough to leave the output to windows.
          if (autoHide)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: DockMetrics.hotZone,
              child: ShellInputRegion(
                debugLabel: 'Dock reveal edge',
                child: MouseRegion(
                  opaque: true,
                  onEnter: (_) => _reveal(),
                  onExit: (_) => _scheduleHide(),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Align(
              alignment: Alignment.bottomCenter,
              heightFactor: 1,
              child: ShellInputRegion(
                debugLabel: 'Dock',
                active: revealed,
                child: MouseRegion(
                  onEnter: (_) => _pointerEnter(),
                  onExit: (_) => _pointerExit(),
                  child: AnimatedSlide(
                    offset: revealed ? Offset.zero : const Offset(0, 1.4),
                    duration: duration,
                    curve: Motion.standard,
                    child: AnimatedOpacity(
                      opacity: revealed ? 1 : 0,
                      duration: duration,
                      curve: Motion.standard,
                      // The margin under the pill belongs to the dock, so the
                      // pointer never leaves the dock while it crosses the gap
                      // between the pill and the edge strip.
                      child: Padding(
                        padding: const EdgeInsets.only(
                          bottom: DockMetrics.bottomMargin,
                        ),
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          clipBehavior: Clip.none,
                          children: [
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: DockMetrics.pillHeightFor(iconSize),
                              child: _GlassPill(
                                radius: radius,
                                opacity: ShellSurfacePresentation.opacityOf(
                                  context,
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: DockMetrics.pillPadding,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (
                                    var index = 0;
                                    index < shown.length;
                                    index++
                                  )
                                    _DockIcon(
                                      key: _iconKeys.putIfAbsent(
                                        shown[index].key,
                                        GlobalKey.new,
                                      ),
                                      entry: shown[index],
                                      iconSize: iconSize,
                                      scale: _scaleAt(index, magnification),
                                      duration: duration,
                                      labelLift: labelLift,
                                      showLabel: _labelIndex == index,
                                      dragging: _dragKey == shown[index].key,
                                      leaving:
                                          _dragOutside && shown[index].pinned,
                                      services: services,
                                      onHover: () => _hover(index),
                                      onTap: () => _tap(shown[index]),
                                      onMenu: (center) =>
                                          _openMenu(shown[index].key, center),
                                      onDragStart: () =>
                                          _dragStart(shown[index].key),
                                      onDragUpdate: _dragUpdate,
                                      onDragEnd: () => _dragEnd(shown[index]),
                                      onDragCancel: _endDrag,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The menu a right click opened, laid over the pill above its icon.
  Widget _buildMenu(
    BuildContext context,
    OverlayChildLayoutInfo layout,
    List<_DockEntry> entries,
    double iconSize,
  ) {
    final key = _menuKey;
    if (key == null) return const SizedBox.shrink();
    final index = entries.indexWhere((entry) => entry.key == key);
    if (index < 0) return const SizedBox.shrink();
    final entry = entries[index];
    final windows = entry.windows;

    final overlay = layout.overlaySize;
    final width = math.min(
      windows.length > 1 ? DockMetrics.menuListWidth : DockMetrics.menuWidth,
      math.max(0.0, overlay.width - 16),
    );
    if (width <= 0) return const SizedBox.shrink();

    // The pill's top edge in the dock's coordinates, then in the overlay's.
    final pillTop =
        layout.childSize.height -
        DockMetrics.bottomMargin -
        DockMetrics.pillHeightFor(iconSize);
    final pointer = _menuPointer;
    final anchor = MatrixUtils.transformPoint(
      layout.childPaintTransform,
      Offset(pointer?.dx ?? layout.childSize.width / 2, pillTop),
    );
    final left = (anchor.dx - width / 2)
        .clamp(8.0, math.max(8.0, overlay.width - width - 8))
        .toDouble();
    final bottom = math.max(
      8.0,
      overlay.height - anchor.dy + DockMetrics.menuGap,
    );

    final actions = <DockMenuAction>[
      if (windows.isNotEmpty)
        DockMenuAction(
          label: windows.length == 1
              ? 'Close'
              : 'Close ${windows.length} windows',
          onTap: () {
            _closeMenu();
            _closeWindows(windows);
          },
        ),
      DockMenuAction(
        label: entry.pinned ? 'Unpin from dock' : 'Pin to dock',
        onTap: () {
          _closeMenu();
          _setPinned(entry, !entry.pinned);
        },
      ),
    ];

    // A grouped icon stands for several windows, so the menu lets the user
    // pick the one to bring forward.
    final listed = windows.length > 1
        ? [
            for (final window in windows)
              DockMenuWindow(
                label: window.title,
                active: window.active,
                onTap: () {
                  _closeMenu();
                  _focusWindow(window);
                },
              ),
          ]
        : const <DockMenuWindow>[];

    return ShellInputRegion(
      debugLabel: 'Dock menu',
      pointerPolicy: ShellPointerPolicy.fullScene,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _closeMenu,
        },
        child: Focus(
          autofocus: true,
          child: Stack(
            children: [
              // Anywhere else closes the menu without doing anything.
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => _closeMenu(),
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
              Positioned(
                left: left,
                bottom: bottom,
                width: width,
                child: DockMenu(
                  title: entry.name,
                  windows: listed,
                  actions: actions,
                  cursor: widget.services.linkCursor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// How large the icon at [index] should be, given the pointer.
  double _scaleAt(int index, double magnification) {
    final hovered = _hovered;
    if (hovered == null || magnification <= 1) return 1;
    final distance = (index - hovered).abs();
    if (distance >= _falloff.length) return 1;
    return 1 + (magnification - 1) * _falloff[distance];
  }

  void _hover(int? index) {
    if (_menuKey != null || _dragKey != null) return;
    if (_hovered == index) return;
    setState(() {
      _hovered = index;
      if (index == null) _labelIndex = null;
    });
    _labelTimer?.cancel();
    _labelTimer = null;
    if (index == null) return;
    _labelTimer = Timer(_labelDelay, () {
      _labelTimer = null;
      if (!mounted || _hovered != index) return;
      setState(() => _labelIndex = index);
    });
  }

  /// The pointer came into the dock.
  void _pointerEnter() {
    _pointerInside = true;
    _reveal();
  }

  /// The pointer left the dock: only a menu keeps it on screen now.
  void _pointerExit() {
    _pointerInside = false;
    _hover(null);
    _scheduleHide();
  }

  /// Brings an auto-hidden dock back on screen.
  void _reveal() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_revealed) return;
    setState(() => _revealed = true);
  }

  /// Takes the dock off screen once the pointer has been away for a moment.
  void _scheduleHide() {
    if (!_autoHide) return;
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_pointerInside || _menuKey != null || _dragKey != null) return;
    _hideTimer = Timer(_hideDelay, () {
      _hideTimer = null;
      if (!mounted || !_autoHide) return;
      if (_pointerInside || _menuKey != null || _dragKey != null) return;
      _labelTimer?.cancel();
      _labelTimer = null;
      setState(() {
        _revealed = false;
        _hovered = null;
        _labelIndex = null;
      });
    });
  }

  /// Opens the menu for one icon, above the pill.
  void _openMenu(String entryKey, Offset globalCenter) {
    if (!ShellSurfacePresentation.visibleOf(context)) return;
    final box = _dockKey.currentContext?.findRenderObject();
    _labelTimer?.cancel();
    _labelTimer = null;
    _hideTimer?.cancel();
    _hideTimer = null;
    setState(() {
      _menuKey = entryKey;
      _menuPointer = box is RenderBox ? box.globalToLocal(globalCenter) : null;
      _hovered = null;
      _labelIndex = null;
    });
    if (!_menuPortal.isShowing) _menuPortal.show();
  }

  void _closeMenu() {
    if (_menuPortal.isShowing) _menuPortal.hide();
    if (_menuKey != null || _menuPointer != null) {
      setState(() {
        _menuKey = null;
        _menuPointer = null;
      });
    }
    _scheduleHide();
  }

  /// Closes every window behind one icon.
  void _closeWindows(List<_DockWindow> windows) {
    final controller = ref.read(shellControllerProvider.notifier);
    for (final window in windows) {
      controller.closeWindow(window.window);
    }
  }

  /// Writes the pinned list the dock keeps in its options.
  void _setPinned(_DockEntry entry, bool pinned) {
    final current = dockPinnedApps.read(ref.read(shellSettingsProvider));
    final tokens = [
      for (final raw in current.split(','))
        if (raw.trim().isNotEmpty) raw.trim(),
    ];
    if (pinned) {
      final value = entry.appId;
      if (!tokens.any(
        (token) => normalizeAppId(token) == normalizeAppId(value),
      )) {
        tokens.add(value);
      }
    } else {
      final token = entry.pinToken;
      tokens.removeWhere(
        (raw) => token != null
            ? raw == token
            : normalizeAppId(raw) == normalizeAppId(entry.appId),
      );
    }
    dockPinnedApps.save(ref, tokens.join(', '));
  }

  /// Raises the app's next window, or launches it when it has none.
  Future<void> _tap(_DockEntry entry) async {
    final windows = entry.windows;
    if (windows.isEmpty) {
      final launchId = entry.launchId;
      if (launchId != null) {
        await widget.services.launchApplication(
          launchId,
          monitorId: widget.monitorId,
        );
      }
      return;
    }
    var target = windows.first;
    for (final window in windows) {
      if (!window.active) {
        target = window;
        break;
      }
    }
    _focusWindow(target);
  }

  /// Brings one window forward, taking its output to the workspace it lives on
  /// first. The host raises a window where it is: without the switch, a window
  /// on another workspace would come forward out of sight.
  void _focusWindow(_DockWindow window) {
    if (!window.minimized && !window.onActiveWorkspace) {
      widget.services.switchWorkspace(
        monitorId: widget.monitorId,
        workspaceId: window.window.workspaceId,
      );
    }
    widget.services.activateWindow(window.id);
  }

  /// Pinned applications first, in the order the user wrote them, then every
  /// running application the catalog knows, then anything left over.
  ///
  /// A window belongs to at most one entry: the catalog matches loosely (an
  /// application may list several window ids, and two catalog entries may
  /// claim the same window), so every window is assigned once and an entry
  /// only reaches the dock through the windows it owns.
  ///
  /// With grouping off, an application's windows are then split into one icon
  /// each, so every running window gets its own icon.
  List<_DockEntry> _entriesFor(
    List<LaunchableApplication> catalog,
    List<_DockWindow> windows,
    String pinned,
    String order,
    bool group,
  ) {
    if (catalog.isEmpty && windows.isEmpty) return const [];

    final owners = _owners(catalog, windows);
    final entries = <_DockEntry>[];
    final entryByKey = <String, int>{};
    final usedApps = <int>{};

    void add(_DockEntry entry) {
      final existing = entryByKey[entry.key];
      if (existing == null) {
        entryByKey[entry.key] = entries.length;
        entries.add(entry);
        return;
      }
      final previous = entries[existing];
      final merged = [...previous.windows];
      final ids = {for (final window in merged) window.id};
      for (final window in entry.windows) {
        if (ids.add(window.id)) merged.add(window);
      }
      entries[existing] = _DockEntry(
        key: previous.key,
        appId: previous.appId,
        name: previous.name,
        launchId: previous.launchId ?? entry.launchId,
        windows: merged,
        pinToken: previous.pinToken ?? entry.pinToken,
      );
    }

    List<_DockWindow> ownedBy(int index) => [
      for (final window in windows)
        if (owners[window.id] == index) window,
    ];

    for (final raw in pinned.split(',')) {
      final token = raw.trim();
      final query = normalizeAppId(token);
      if (query.isEmpty) continue;
      final index = catalog.indexWhere(
        (app) =>
            normalizeAppId(app.appId) == query ||
            normalizeAppId(app.id) == query ||
            normalizeAppId(app.name) == query,
      );
      if (index >= 0) {
        if (!usedApps.add(index)) continue;
        final app = catalog[index];
        add(
          _DockEntry(
            key: normalizeAppId(app.appId),
            appId: app.appId,
            name: app.name,
            launchId: app.id,
            windows: ownedBy(index),
            pinToken: token,
          ),
        );
        continue;
      }
      final orphans = [
        for (final window in windows)
          if (!owners.containsKey(window.id) &&
              normalizeAppId(window.appId) == query)
            window,
      ];
      if (orphans.isEmpty) continue;
      add(
        _DockEntry(
          key: query,
          appId: orphans.first.appId,
          name: orphans.first.appId,
          launchId: null,
          windows: orphans,
          pinToken: token,
        ),
      );
    }

    for (var index = 0; index < catalog.length; index++) {
      if (usedApps.contains(index)) continue;
      final appWindows = ownedBy(index);
      if (appWindows.isEmpty) continue;
      final app = catalog[index];
      add(
        _DockEntry(
          key: normalizeAppId(app.appId),
          appId: app.appId,
          name: app.name,
          launchId: app.id,
          windows: appWindows,
        ),
      );
    }

    final orphans = <String, List<_DockWindow>>{};
    for (final window in windows) {
      if (owners.containsKey(window.id)) continue;
      orphans.putIfAbsent(normalizeAppId(window.appId), () => []).add(window);
    }
    for (final orphan in orphans.entries) {
      add(
        _DockEntry(
          key: orphan.key,
          appId: orphan.value.first.appId,
          name: orphan.value.first.appId,
          launchId: null,
          windows: orphan.value,
        ),
      );
    }

    if (group) return _arranged(entries, order);
    return _arranged([
      for (final entry in entries)
        if (entry.windows.length <= 1)
          entry
        else
          for (final window in entry.windows)
            _DockEntry(
              key: '${entry.key}#${window.id}',
              appId: entry.appId,
              name: entry.name,
              launchId: null,
              windows: [window],
              pinToken: entry.pinToken,
            ),
    ], order);
  }

  /// Puts the icons in the order the user dragged them into.
  List<_DockEntry> _arranged(List<_DockEntry> entries, String order) =>
      arrangeByAppOrder(entries, order, appIdOf: (entry) => entry.appId);

  /// The icons as they would sit if the drag ended now.
  List<_DockEntry> _preview(List<_DockEntry> entries) {
    final key = _dragKey;
    if (key == null) return entries;
    final index = entries.indexWhere((entry) => entry.key == key);
    if (index < 0) return entries;
    final rest = [
      for (final entry in entries)
        if (entry.key != key) entry,
    ];
    final at = (_dragIndex ?? index).clamp(0, rest.length);
    return [...rest.take(at), entries[index], ...rest.skip(at)];
  }

  /// The user took hold of an icon and is moving it.
  void _dragStart(String key) {
    if (_menuKey != null) _closeMenu();
    _labelTimer?.cancel();
    _labelTimer = null;
    _hideTimer?.cancel();
    _hideTimer = null;
    setState(() {
      _dragKey = key;
      _dragIndex = _entries.indexWhere((entry) => entry.key == key);
      _dragGlobal = null;
      _dragOutside = false;
      _hovered = null;
      _labelIndex = null;
    });
  }

  /// The pointer moved: count the icons left of it to find the slot the
  /// dragged icon would land in.
  void _dragUpdate(Offset global) {
    final key = _dragKey;
    if (key == null) return;
    final dock = _dockKey.currentContext?.findRenderObject();
    if (dock is! RenderBox) return;
    final pointerX = dock.globalToLocal(global).dx;
    var slot = 0;
    for (final entry in _shown) {
      if (entry.key == key) continue;
      final box = _iconKeys[entry.key]?.currentContext?.findRenderObject();
      if (box is! RenderBox) continue;
      final center = box.localToGlobal(box.size.center(Offset.zero)).dx;
      if (center < pointerX) slot++;
    }
    final outside = _isOutside(global);
    if (_dragGlobal == global &&
        _dragIndex == slot &&
        _dragOutside == outside) {
      return;
    }
    setState(() {
      _dragGlobal = global;
      _dragIndex = slot;
      _dragOutside = outside;
    });
  }

  /// The user let go: the icons keep the order they settled in, and a pinned
  /// icon dropped outside the dock leaves the pin behind with it.
  void _dragEnd(_DockEntry entry) {
    final global = _dragGlobal;
    final settled = _shown.isEmpty ? _entries : _shown;
    _endDrag();
    _saveOrder(settled);
    if (entry.pinned && _isOutside(global)) _setPinned(entry, false);
  }

  /// Ends a drag without changing anything.
  void _endDrag() {
    if (_dragKey == null && _dragIndex == null && _dragGlobal == null) return;
    setState(() {
      _dragKey = null;
      _dragIndex = null;
      _dragGlobal = null;
      _dragOutside = false;
    });
    _scheduleHide();
  }

  /// Whether the pointer is off the dock's own strip of the screen.
  bool _isOutside(Offset? global) {
    if (global == null) return false;
    final box = _dockKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return false;
    final local = box.globalToLocal(global);
    return local.dy < 0 || local.dx < 0 || local.dx > box.size.width;
  }

  /// Writes the order the icons settled in, as the application ids that were
  /// on screen. Anything closed since keeps the dock's own place when it
  /// comes back.
  void _saveOrder(List<_DockEntry> shown) {
    final tokens = <String>[];
    for (final entry in shown) {
      final token = normalizeAppId(entry.appId);
      if (token.isNotEmpty && !tokens.contains(token)) tokens.add(token);
    }
    final value = tokens.join(', ');
    if (value == dockOrder.read(ref.read(shellSettingsProvider)).trim()) return;
    dockOrder.save(ref, value);
  }

  /// Which catalog entry owns each window. An exact application-id match wins,
  /// so the dock shows the entry the window itself names when there is one;
  /// otherwise the first catalog entry listing the window's id takes it.
  Map<int, int> _owners(
    List<LaunchableApplication> catalog,
    List<_DockWindow> windows,
  ) {
    final owners = <int, int>{};
    for (var index = 0; index < catalog.length; index++) {
      final key = normalizeAppId(catalog[index].appId);
      for (final window in windows) {
        if (owners.containsKey(window.id)) continue;
        if (normalizeAppId(window.appId) == key) owners[window.id] = index;
      }
    }
    for (var index = 0; index < catalog.length; index++) {
      final ids = {
        for (final id in catalog[index].windowAppIds) normalizeAppId(id),
      };
      for (final window in windows) {
        if (owners.containsKey(window.id)) continue;
        if (ids.contains(normalizeAppId(window.appId))) {
          owners[window.id] = index;
        }
      }
    }
    return owners;
  }

  /// Whether a window belongs on this dock: the workspace on screen, unless
  /// the dock lists every workspace. A minimized or pinned window is reachable
  /// from wherever it is.
  static bool _inScope(
    DenialWindow window,
    bool allWorkspaces,
    int activeWorkspace,
  ) =>
      allWorkspaces ||
      window.workspaceId == activeWorkspace ||
      window.minimized ||
      window.pinned;
}

/// The glass behind the icons. It keeps the pill's height fixed; icons grow
/// out of it.
class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.radius, required this.opacity});

  final BorderRadius radius;
  final Animation<double> opacity;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.22),
            blurRadius: 18,
            spreadRadius: -6,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ShellBackdropBlur(
        opacity: opacity,
        blur: theme.effectivePanelOpacity < 1,
        separateChild: true,
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.panelColor(colors.surfaceContainer),
            borderRadius: radius,
            border: Border.all(color: colors.hairline),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// One icon with its running indicator and, after a short hover, its name.
class _DockIcon extends StatelessWidget {
  const _DockIcon({
    required this.entry,
    required this.iconSize,
    required this.scale,
    required this.duration,
    required this.labelLift,
    required this.showLabel,
    required this.dragging,
    required this.leaving,
    required this.services,
    required this.onHover,
    required this.onTap,
    required this.onMenu,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
    super.key,
  });

  final _DockEntry entry;
  final double iconSize;
  final double scale;
  final Duration duration;
  final double labelLift;
  final bool showLabel;

  /// Whether the user is carrying this icon to another place.
  final bool dragging;

  /// Whether it is being carried out of the dock, where a pinned icon is let
  /// go when it is dropped.
  final bool leaving;

  final ShellServices services;
  final VoidCallback onHover;
  final VoidCallback onTap;

  /// The icon was asked for its menu; the argument is its centre on screen.
  final ValueChanged<Offset> onMenu;

  final VoidCallback onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    final side = iconSize * scale;
    final indicator = entry.wantsAttention
        ? theme.accent
        : entry.active
        ? colors.textPrimary
        : entry.onActiveWorkspace
        ? colors.textTertiary
        : colors.textTertiary.withValues(alpha: 0.45);
    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        MouseRegion(
          onEnter: (_) => onHover(),
          cursor: services.linkCursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onPanStart: (_) => onDragStart(),
            onPanUpdate: (details) => onDragUpdate(details.globalPosition),
            onPanEnd: (_) => onDragEnd(),
            onPanCancel: onDragCancel,
            onSecondaryTapDown: (details) {
              final box = context.findRenderObject();
              onMenu(
                box is RenderBox
                    ? box.localToGlobal(box.size.center(Offset.zero))
                    : details.globalPosition,
              );
            },
            child: Semantics(
              button: true,
              selected: entry.active,
              label: entry.name,
              child: AnimatedContainer(
                duration: duration,
                curve: Motion.standard,
                width: side + DockMetrics.iconGap,
                child: AnimatedOpacity(
                  opacity: leaving ? 0.4 : 1,
                  duration: duration,
                  child: AnimatedScale(
                    scale: dragging ? 1.1 : 1,
                    duration: duration,
                    curve: Motion.standard,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // The slot keeps its height so the pill never grows; the
                        // icon is laid out at its magnified size and paints above
                        // the pill.
                        SizedBox(
                          height: iconSize,
                          child: OverflowBox(
                            alignment: Alignment.bottomCenter,
                            minWidth: 0,
                            maxWidth: double.infinity,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: AnimatedContainer(
                              duration: duration,
                              curve: Motion.standard,
                              width: side,
                              height: side,
                              child: services.buildApplicationIcon(
                                context,
                                entry.appId,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: DockMetrics.indicatorGap),
                        AnimatedContainer(
                          duration: duration,
                          curve: Motion.standard,
                          width: DockMetrics.indicatorSize,
                          height: DockMetrics.indicatorSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: entry.running
                                ? indicator
                                : indicator.withValues(alpha: 0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (showLabel)
          Positioned(
            bottom: labelLift,
            child: _DockLabel(text: entry.label, duration: duration),
          ),
      ],
    );
  }
}

/// The name of the icon under the pointer.
class _DockLabel extends StatelessWidget {
  const _DockLabel({required this.text, required this.duration});

  final String text;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final theme = context.shellTheme;
    final colors = context.shellColors;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: duration,
        curve: Motion.standard,
        builder: (context, value, child) =>
            Opacity(opacity: value, child: child),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.cardColor(colors.surfaceContainerHighest),
              borderRadius: BorderRadius.circular(theme.chipRadius),
              border: Border.all(color: colors.hairline),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.text.systemBarCaption.copyWith(
                  color: colors.panelText,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
