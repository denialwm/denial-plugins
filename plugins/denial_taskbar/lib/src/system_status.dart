import 'package:denial_flutter_sdk/controls.dart';
import 'package:denial_flutter_sdk/effects.dart';
import 'package:denial_flutter_sdk/services.dart';
import 'package:denial_flutter_sdk/surfaces.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'flyout.dart';
import 'neutral_color.dart';

String _percent(ShellStrings strings, double value) =>
    '${strings.numberValue((value * 100).round())}${strings.percentSign}';

class TaskbarNetwork extends ConsumerWidget {
  const TaskbarNetwork({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = ShellServicesScope.of(context);
    final network = ref.watch(services.connectedWifi);
    final strings = services.strings(context);
    final label = [
      strings.wifiTitle,
      network?.ssid ?? strings.notConnected,
      if (network != null) _percent(strings, network.strength / 100),
    ].join(', ');
    return Semantics(
      label: label,
      image: true,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: WifiStatusIcon(
            active: network != null,
            strength: network?.strength ?? 0,
            color: taskbarForeground(context),
            size: 22,
          ),
        ),
      ),
    );
  }
}

class TaskbarVolume extends ConsumerStatefulWidget {
  const TaskbarVolume({required this.monitorId, super.key});

  final int monitorId;

  @override
  ConsumerState<TaskbarVolume> createState() => _TaskbarVolumeState();
}

class _TaskbarVolumeState extends ConsumerState<TaskbarVolume> {
  final _flyout = TaskbarFlyout('Taskbar volume flyout');
  final _buttonFocus = FocusNode(debugLabel: 'Taskbar volume');
  ShellAudioServices? _audio;
  double? _pendingVolume;

  void _finishInteraction() {
    if (_pendingVolume case final value?) {
      _pendingVolume = null;
      _audio?.commitVolume(value);
    }
  }

  void _close() {
    _finishInteraction();
    _flyout.close();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!ShellSurfacePresentation.visibleOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !ShellSurfacePresentation.visibleOf(context)) _close();
      });
    }
  }

  @override
  void dispose() {
    _close();
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = ShellServicesScope.of(context);
    _audio = services;
    final volume = ref.watch(services.volume);
    final open = _flyout.isOpen(ref);
    // An outside tap closes the flyout in the popup host, mid-drag too.
    if (!open && _pendingVolume != null) _finishInteraction();
    final strings = services.strings(context);
    final label = '${strings.volumeTitle}, ${_percent(strings, volume)}';
    return SizedBox(
      width: 44,
      height: 44,
      child: CompositedTransformTarget(
        link: _flyout.link,
        child: Semantics(
          label: label,
          expanded: open,
          child: IconButton(
            focusNode: _buttonFocus,
            onPressed: () {
              if (open) {
                _close();
              } else {
                _flyout.show(
                  ref,
                  services: services,
                  targetAnchor: Alignment.topCenter,
                  followerAnchor: Alignment.bottomCenter,
                  builder: (context, close) =>
                      _buildFlyout(context, services, close),
                );
              }
            },
            style: IconButton.styleFrom(
              minimumSize: const Size.square(44),
              shape: RoundedRectangleBorder(
                borderRadius: context.shellTheme.borderRadius(4),
              ),
            ),
            icon: Icon(
              volume <= .01
                  ? Icons.volume_off_rounded
                  : volume < .5
                  ? Icons.volume_down_rounded
                  : Icons.volume_up_rounded,
              color: taskbarForeground(context),
              size: 22,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlyout(
    BuildContext context,
    ShellServices services,
    VoidCallback close,
  ) {
    final strings = services.strings(context);
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(context.shellTheme.panelRadius);
    return Consumer(
      builder: (context, ref, _) {
        final volume = ref.watch(services.volume);
        void adjust(double value) =>
            services.commitVolume(value.clamp(0.0, 1.0));
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                adjust(volume + .05),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                adjust(volume + .05),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                adjust(volume - .05),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                adjust(volume - .05),
            const SingleActivator(LogicalKeyboardKey.home): () => adjust(0),
            const SingleActivator(LogicalKeyboardKey.end): () => adjust(1),
          },
          child: Focus(
            autofocus: true,
            child: SizedBox(
              width: 88,
              height: 276,
              child: ShellBackdropBlur(
                blur: context.shellTheme.effectivePanelOpacity < 1,
                separateChild: true,
                borderRadius: radius,
                child: Material(
                  color: context.shellTheme.panelColor(colors.surfaceContainer),
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: colors.outlineVariant),
                    borderRadius: radius,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _percent(strings, volume),
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: taskbarForeground(context)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: SizedBox(
                            width: 48,
                            child: Semantics(
                              slider: true,
                              label: strings.volumeTitle,
                              value: _percent(strings, volume),
                              onIncrease: () => adjust(volume + .05),
                              onDecrease: () => adjust(volume - .05),
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: RangeBar(
                                  value: volume,
                                  activeColor: context.shellTheme.accent,
                                  inactiveColor:
                                      context.shellColors.volumeTrack,
                                  height: 48,
                                  onChangeStart: () {
                                    _pendingVolume = volume;
                                    services.beginVolumeInteraction();
                                  },
                                  onChanged: (value) {
                                    _pendingVolume = value;
                                    services.setVolume(value);
                                  },
                                  onChangeEnd: (value) {
                                    _pendingVolume = null;
                                    services.commitVolume(value);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
