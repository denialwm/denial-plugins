import 'package:denial_window_frames/src/double_click.dart';

void main() {
  Duration ms(int value) => Duration(milliseconds: value);
  void check(bool actual, bool expected, String what) {
    if (actual != expected) throw StateError('$what: $actual != $expected');
  }

  var clicks = DoubleClick();
  check(clicks.press(ms(1000), 10, 10), false, 'first press');
  check(clicks.press(ms(1200), 12, 9), true, 'close second press');
  check(clicks.press(ms(1300), 10, 10), false, 'third press starts over');
  check(clicks.press(ms(1400), 10, 10), true, 'fourth press completes');

  clicks = DoubleClick();
  clicks.press(ms(1000), 10, 10);
  check(clicks.press(ms(1401), 10, 10), false, 'late press');
  check(clicks.press(ms(1500), 10, 10), true, 'press after a late one');

  clicks = DoubleClick();
  clicks.press(ms(1000), 10, 10);
  check(clicks.press(ms(1100), 30, 10), false, 'press far to the side');
  check(clicks.press(ms(1200), 30, 17), false, 'press far below');
}
