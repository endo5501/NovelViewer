import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/synthesis_foreground_gate.dart';

/// Whether TTS synthesis may run now; see [SynthesisForegroundGate].
final synthesisForegroundGateProvider = Provider<SynthesisForegroundGate>(
  (ref) => const AlwaysForegroundGate(),
);
