import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../data/synthesis_foreground_gate.dart';

/// Whether TTS synthesis may run now; see [SynthesisForegroundGate].
///
/// Kept for the app's lifetime rather than per playback, and created when the
/// controls appear, so that a trip to the background is seen even when it
/// starts before playback does. It starts from the lifecycle state at hand.
final synthesisForegroundGateProvider = Provider<SynthesisForegroundGate>((
  ref,
) {
  if (ref.watch(platformCapabilitiesProvider).backgroundSynthesis) {
    return const AlwaysForegroundGate();
  }
  final gate = AppLifecycleForegroundGate(
    initialState:
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
  );
  WidgetsBinding.instance.addObserver(gate);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(gate));
  return gate;
});
