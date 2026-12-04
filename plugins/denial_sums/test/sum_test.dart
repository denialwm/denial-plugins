import 'package:denial_sums/src/sum.dart';

void main() {
  const answers = {
    '12*(3+4)': '84',
    '0.1 + 0.2': '0.3',
    '1,5 x 2': '3',
    '2^3^2': '512',
    '-2^2': '-4',
    '10-4-3': '3',
    '7/2': '3.5',
    '42': null,
    '-5': null,
    '7-zip': null,
    '1/0': null,
    '(1+2': null,
    'firefox': null,
    '1.2.3+1': null,
  };
  for (final MapEntry(key: query, value: expected) in answers.entries) {
    final answer = answerTo(query);
    if (answer != expected) throw StateError('$query: $answer != $expected');
  }
}
