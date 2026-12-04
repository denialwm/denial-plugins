import 'dart:math' as math;

/// What [query] adds up to, or null when it is not a sum.
String? answerTo(String query) {
  final text = query
      .replaceAll(' ', '')
      .replaceAll(',', '.')
      .replaceAll(RegExp('[x×]'), '*')
      .replaceAll('÷', '/');
  // A plain number is something to search for.
  if (double.tryParse(text) != null) return null;
  try {
    final value = _Sum(text).read();
    if (!value.isFinite) return null;
    // Twelve digits hide what binary fractions leave behind: 0.1 + 0.2.
    final rounded = double.parse(value.toStringAsPrecision(12));
    return rounded == rounded.truncateToDouble() && rounded.abs() < 1e15
        ? '${rounded.toInt()}'
        : '$rounded';
  } on FormatException {
    return null;
  }
}

/// `+` and `-` bind loosest, then `*` and `/`, then a sign, then `^`.
final class _Sum {
  _Sum(this._text);

  final String _text;
  int _at = 0;

  double read() {
    final value = _terms();
    if (_at != _text.length) throw const FormatException();
    return value;
  }

  bool _take(String symbol) {
    if (!_text.startsWith(symbol, _at)) return false;
    _at++;
    return true;
  }

  double _terms() {
    var value = _factors();
    while (true) {
      if (_take('+')) {
        value += _factors();
      } else if (_take('-')) {
        value -= _factors();
      } else {
        return value;
      }
    }
  }

  double _factors() {
    var value = _signed();
    while (true) {
      if (_take('*')) {
        value *= _signed();
      } else if (_take('/')) {
        value /= _signed();
      } else {
        return value;
      }
    }
  }

  double _signed() => _take('-') ? -_signed() : _power();

  double _power() {
    final base = _number();
    return _take('^') ? math.pow(base, _signed()).toDouble() : base;
  }

  double _number() {
    if (_take('(')) {
      final value = _terms();
      if (!_take(')')) throw const FormatException();
      return value;
    }
    final digits = RegExp(r'[0-9.]+').matchAsPrefix(_text, _at);
    if (digits == null) throw const FormatException();
    _at = digits.end;
    return double.parse(digits[0]!);
  }
}
