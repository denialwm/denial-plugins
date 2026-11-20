# Denial window frames

Windows-style frames for every decorated window on the reference desktop. Its
annotated `WindowFramesPlugin` implements the public `ShellWindowFrame`
contract.

- A 40-logical-pixel title bar with the application's icon and the window's
  title, and a 1-pixel border on the other three sides. A maximized window
  keeps the title bar and has no border.
- Minimize, maximize or restore, and close buttons at the right end. The close
  button turns red under the pointer.
- Drag the title bar, with the primary mouse button or a finger, to move the
  window. Double click it, or double tap it, to maximize or restore.
- Drag the top edge of the title bar, a border or a corner to resize. An
  invisible band 12 logical pixels wide around the window resizes it too, so
  a finger can; the pointer shows the resize cursor there. A maximized window
  has no band.
- Light and dark colours follow the shell theme; a window without the keyboard
  has a dimmed title.
- Windows that draw their own title bar, and fullscreen windows, have no
  frame. Corners are square.

The plugin keeps no window state. Each control is one of the compositor's own
calls (`beginWindowMove`, `beginWindowResize`, `placeWindow`,
`minimizeWindow`, `closeWindow`); the desktop then shows what the compositor
did. It has no shell implementation imports.

The frame is declared to the compositor when the shell starts, so maximized
windows, tiles and snapped places already leave room for the title bar.

## Development and installation

This package lives at `plugins/denial_window_frames` in the
[Denial plugin collection](https://github.com/denialwm/denial-plugins). It
needs a Denial whose SDK has `package:denial_flutter_sdk/window_frames.dart`.

Follow the collection's [development guide](../../docs/DEVELOPMENT.md) for
manual SDK overrides, editor setup, checks, and installation.

The pure Dart check is `test/double_click_test.dart`. Run it with Denial's
matching `dart` executable. Visual validation belongs to the user.
