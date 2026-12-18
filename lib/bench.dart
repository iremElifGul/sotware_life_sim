import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// `--dart-define=BENCH=true` ile açılır: oyun kendi kendine oynar ve
/// her 5 saniyede FPS ölçümünü loglar.
const bench = bool.fromEnvironment('BENCH');

void startFrameMetrics() {
  final frames = <double>[];
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      frames.add(t.totalSpan.inMicroseconds / 1000);
    }
  });
  Timer.periodic(const Duration(seconds: 5), (_) {
    if (frames.isEmpty) return;
    final sorted = [...frames]..sort();
    final worst = sorted.sublist((sorted.length * 0.99).floor());
    final worstAvg = worst.reduce((a, b) => a + b) / worst.length;
    final avgMs = frames.reduce((a, b) => a + b) / frames.length;
    final slow = frames.where((f) => f > 22).length;
    final low1 = 1000 / (worstAvg < 16.67 ? 16.67 : worstAvg);
    debugPrint('[BENCH] fps=${(frames.length / 5).toStringAsFixed(1)} '
        'low1=${low1.toStringAsFixed(1)} avgFrameMs=${avgMs.toStringAsFixed(2)} '
        'slow(>22ms)=$slow');
    frames.clear();
  });
}
