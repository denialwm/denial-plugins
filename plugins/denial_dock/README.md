# Dock

A macOS-style dock for Denial. Icons sit in a glass pill on the bottom edge of
the default outputs, grow under the pointer, and raise or launch applications.
The dock reserves no work area: windows may use the whole output.

## What it provides

| Contract | Class | What it does |
| --- | --- | --- |
| `ShellSurface` | `DockSurface` | `denial_dock.panel`, on `ShellSurfaceLayer.aboveWindows`, bottom edge of every default output |
| `ShellSettingsPage` | `DockSettingsPage` | The "Dock" page in Denial settings |

## Options

- **Auto-hide** — keep the dock off screen until the pointer reaches the bottom
  edge. On by default.
- **Icon size** — side of an icon at rest, 32 to 52 px.
- **Magnify on hover** — grow the icon under the pointer and its two neighbours.
- **Magnification** — how large the hovered icon grows, 1.0 to 2.2.
- **Group windows** — one icon per application. Turn it off for one icon per
  open window. On by default.
- **Windows from** — list the windows of the workspace on screen, or of every
  workspace on the output. This workspace by default.
- **Pinned apps** — application ids kept in the dock whether or not they run,
  separated by commas. Empty means running apps only. Right-clicking an icon
  adds or removes its application here.

## Behaviour

- Without a remembered arrangement the dock lists pinned applications in the
  order written, then every running application the catalog knows, then any
  window the catalog does not know. A dragged arrangement comes first.
- One window belongs to one icon. A window is claimed once — an exact
  application-id match first, otherwise the first catalog entry listing the
  window's id — so two catalog entries that both claim a window, or a window
  whose id is not the catalog's id, cannot show up twice.
- With grouping off, an application's windows become one icon each, named by
  their own window title.
- Clicking a running app raises its next window; clicking a pinned app that is
  not running launches it. When the window lives on another workspace, the
  dock takes the output to that workspace first and then raises the window —
  the host raises a window where it sits, so without the switch it would come
  forward out of sight. A minimized window is unminimized onto the workspace on
  screen instead.
- Icons can be dragged into any order, pinned or not, and an unpinned icon
  may be dropped among the pinned ones: the arrangement is kept in
  `denial_dock.order` as application ids, and anything the order does not
  mention keeps the dock's own order behind the arranged ones. Dragging a
  pinned icon out of the dock's strip and letting go unpins it.
- Right-clicking an icon opens a menu above the pill. For a grouped icon that
  stands for several windows, the menu first lists them by title — click one to
  focus it, the focused one marked with an accent dot. Below that: close the
  icon's window (or all of its windows when they share one icon), and pin or
  unpin the application. The menu closes on Escape or a click anywhere else.
- The dot under an icon shows running (dim), focused (bright) or
  wants-attention (accent). A window that lives on another workspace keeps a
  faint dot.
- Hovering an icon for about half a second shows the name of its window (the
  application name when it has no window) above the pill.
- Magnification follows `Motion.scaled` and settles at once when the user asks
  for reduced motion.

## Auto-hide

The pill keeps one height whatever the pointer does: icons are laid out at
their magnified size but paint above the pill, so the glass never grows.

With auto-hide on, the surface stays mounted but empty: a 4 px strip along the
bottom edge is the only part of the output the dock claims, and the pointer
reaching it brings the pill back. Moving off the pill hides it again after
0.4 s. Because the plugin contributes no `ShellWorkArea`, the compositor never
reserves space for the dock and windows reach the bottom edge; a work-area
reservation is a pure function of `ShellLayoutSettings` and cannot read plugin
options, so it could not follow the toggle.

## Geometry

`DockMetrics` in `lib/src/dock_options.dart` derives the pill height, the label
lift and the strip the surface is given from the options, so placement and the
widget agree. The dragged arrangement is pure code in `lib/src/dock_order.dart`,
checked by `dart test/dock_order_test.dart`.

## Rebuilding

```sh
denial-plugins apply
```

Editing the plugin's Dart and applying again replaces the running shell; no
compositor restart is needed.
