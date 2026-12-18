import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'game.dart';
import 'puzzles.dart';

/// Bilgisayara oturunca açılan ekran: "Bug Avcısı" mini oyunu.
class ComputerScreen extends StatefulWidget {
  const ComputerScreen(
      {super.key, required this.game, required this.onClose, this.autoSolve = false});
  final Game game;
  final VoidCallback onClose;

  /// Ölçüm modunda doğru satırı kendisi seçer.
  final bool autoSolve;

  @override
  State<ComputerScreen> createState() => _ComputerScreenState();
}

class _ComputerScreenState extends State<ComputerScreen>
    with SingleTickerProviderStateMixin {
  static const _bg = Color(0xFF1E1F26), _mono = 'Menlo';
  final _rng = math.Random();
  late final _timer = AnimationController(
      vsync: this, duration: const Duration(seconds: 20))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _answer(-1);
    });
  late Puzzle _puzzle;
  String? _feedback;
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  bool get _tired => widget.game.energy.value < 10;

  void _next() {
    _puzzle = puzzles[_rng.nextInt(puzzles.length)];
    if (_tired) return;
    _timer.forward(from: 0);
    if (widget.autoSolve) {
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) _answer(_puzzle.bug);
      });
    }
  }

  void _answer(int line) {
    if (_tired || !_timer.isAnimating && line != -1) return;
    _timer.stop();
    setState(() {
      _ok = line == _puzzle.bug;
      if (_ok) {
        widget.game.solved(_puzzle.reward);
        _feedback = 'Doğru! +${_puzzle.reward}\$  ${_puzzle.fix}';
      } else {
        widget.game.mistake();
        _feedback = line == -1
            ? 'Süre doldu! ${_puzzle.fix}'
            : 'Yanlış satır. ${_puzzle.fix}';
      }
      _next();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.all(16),
      child: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF3FA9F5), width: 2),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Text('DevOS · Bug Avcısı',
                    style: TextStyle(
                        color: Color(0xFF3FA9F5),
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
                const Spacer(),
                ValueListenableBuilder(
                  valueListenable: widget.game.money,
                  builder: (_, m, _) => Text('$m\$',
                      style: const TextStyle(color: Colors.greenAccent)),
                ),
                const SizedBox(width: 12),
                TextButton(
                    onPressed: widget.onClose, child: const Text('Kalk')),
              ]),
              const SizedBox(height: 8),
              AnimatedBuilder(
                animation: _timer,
                builder: (_, _) => LinearProgressIndicator(
                  value: 1 - _timer.value,
                  color: _timer.value > 0.75 ? Colors.redAccent : Colors.amber,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 12),
              if (_tired)
                const Expanded(
                  child: Center(
                    child: Text(
                        'Çok yorgunsun, kod yazamıyorsun.\nKalk ve yatakta uyu.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 16)),
                  ),
                )
              else ...[
                Text('Görev: ${_puzzle.task}  Hatalı satıra dokun.',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    itemCount: _puzzle.lines.length,
                    itemBuilder: (_, i) => InkWell(
                      onTap: () => _answer(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          '${(i + 1).toString().padLeft(2)}  ${_puzzle.lines[i]}',
                          style: const TextStyle(
                              fontFamily: _mono,
                              color: Color(0xFFD7DAE0),
                              fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (_feedback != null)
                Text(_feedback!,
                    style: TextStyle(
                        color: _ok ? Colors.greenAccent : Colors.orangeAccent)),
            ],
          ),
        ),
      ),
    );
  }
}
