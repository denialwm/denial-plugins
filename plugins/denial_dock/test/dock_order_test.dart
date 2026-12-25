import 'package:denial_dock/src/dock_order.dart';

typedef Entry = ({int id, String app});

void main() {
  const entries = <Entry>[
    (id: 1, app: 'thunar.desktop'),
    (id: 2, app: 'firefox-esr.desktop'),
    (id: 3, app: 'org.denialwm.Settings.desktop'),
  ];
  void check(String order, String expected, {List<Entry>? from}) {
    final actual = arrangeByAppOrder(
      from ?? entries,
      order,
      appIdOf: (entry) => entry.app,
    ).map((entry) => entry.id).join(',');
    if (actual != expected) throw StateError('$order: $actual != $expected');
  }

  // A named order moves the icons it names, case and suffix ignored.
  check('firefox-esr, thunar', '2,1,3');
  check('FIREFOX-ESR.desktop,  Thunar.Desktop', '2,1,3');
  // Applications the order does not mention stay behind in the dock's order.
  check('org.denialwm.settings', '3,1,2');
  // Blank orders, unknown ids and repeated ids leave the arrangement alone.
  check('', '1,2,3');
  check('  ,  ,', '1,2,3');
  check('nothing, firefox-esr, firefox-esr', '2,1,3');
  // One application's windows stay together and keep their own order.
  check(
    'firefox-esr',
    '4,2,5,1,3',
    from: const [
      (id: 1, app: 'thunar.desktop'),
      (id: 4, app: 'firefox-esr.desktop'),
      (id: 2, app: 'firefox-esr.desktop'),
      (id: 5, app: 'firefox-esr.desktop'),
      (id: 3, app: 'org.denialwm.Settings.desktop'),
    ],
  );
  // Dragging an unpinned application past a pinned one is just an order.
  check(
    'foot, thunar',
    '6,1,2,3',
    from: const [
      (id: 1, app: 'thunar.desktop'),
      (id: 2, app: 'firefox-esr.desktop'),
      (id: 3, app: 'org.denialwm.Settings.desktop'),
      (id: 6, app: 'foot'),
    ],
  );
  if (normalizeAppId(' Thunar.DESKTOP ') != 'thunar') {
    throw StateError('normalizeAppId');
  }
  if (normalizeAppId('org.denialwm.Settings.desktop') !=
      'org.denialwm.settings') {
    throw StateError('normalizeAppId case');
  }
}
