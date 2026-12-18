import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'bench.dart';
import 'engine/baked_mesh.dart';
import 'game/computer_screen.dart';
import 'game/game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(
      [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  if (bench) startFrameMetrics();
  runApp(const DevLifeApp());
}

class DevLifeApp extends StatelessWidget {
  const DevLifeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Dev Life',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: const GameScreen(),
      );
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin {
  final _game = Game(autopilot: bench);
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _computer = false;
  String? _toast;
  Timer? _benchTimer;
  final _stick = ValueNotifier(Offset.zero);

  @override
  void initState() {
    super.initState();
    _ticker.start();
    // Oda yüklenemezse basit odayla devam edilir, oyun çökmez.
    _loadRoom();
    if (bench) {
      // Her 12 sn'de bilgisayarı 4 sn aç: menü + 3D geçişini de ölçer.
      _benchTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        _setComputer(true);
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) _setComputer(false);
        });
      });
    }
  }

  Future<void> _loadRoom() async {
    try {
      _game.baked = await BakedMesh.load();
    } catch (e) {
      debugPrint('Pişirilmiş oda yüklenemedi: $e');
    }
  }

  @override
  void dispose() {
    _benchTimer?.cancel();
    _ticker.dispose();
    _game.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    _game.update(dt);
  }

  /// Bilgisayar açıkken 3D döngüsü durur: pil ve ısı için.
  void _setComputer(bool open) {
    setState(() => _computer = open);
    if (open) {
      _ticker.stop();
    } else {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _act(Spot s) {
    if (s == Spot.computer) {
      _game.move = Offset.zero;
      _stick.value = Offset.zero;
      _setComputer(true);
    } else if (s == Spot.bed) {
      _game.sleep();
      setState(() => _toast = 'Güzel uyudun. Gün ${_game.day.value} başladı!');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _toast = null);
      });
    }
  }

  /// Joystick merkezi ekranın sol altında (30 px boşluk, 60 px yarıçap).
  void _stickTo(Offset p) {
    const r = 60.0;
    final h = MediaQuery.sizeOf(context).height;
    var d = p - Offset(30 + r, h - 30 - r);
    if (d.distance > r) d = d / d.distance * r;
    _stick.value = d;
    _game.move = d / r;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _RoomPainter(_game)),
          ),
        ),
        // Sol yarı: yürüme, sağ yarı: bakma.
        Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (d) => _stickTo(d.localPosition),
              onPanUpdate: (d) => _stickTo(d.localPosition),
              onPanEnd: (_) {
                _stick.value = Offset.zero;
                _game.move = Offset.zero;
              },
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => _game.look(d.delta.dx, d.delta.dy),
            ),
          ),
        ]),
        const Center(
            child: Icon(Icons.add, size: 18, color: Colors.white70)),
        Positioned(left: 16, top: 12, child: SafeArea(child: _Hud(_game))),
        Positioned(
          left: 30,
          bottom: 30,
          child: IgnorePointer(
            child: ValueListenableBuilder(
              valueListenable: _stick,
              builder: (_, o, _) => _Joystick(o),
            ),
          ),
        ),
        Positioned(
          right: 40,
          bottom: 40,
          child: ValueListenableBuilder(
            valueListenable: _game.spot,
            builder: (_, s, _) => s == Spot.none
                ? const SizedBox.shrink()
                : FilledButton.icon(
                    onPressed: () => _act(s),
                    icon: Icon(s == Spot.computer
                        ? Icons.computer
                        : Icons.bedtime),
                    label: Text(s == Spot.computer
                        ? 'Bilgisayara otur'
                        : 'Uyu'),
                  ),
          ),
        ),
        if (_toast != null)
          Align(
            alignment: const Alignment(0, -0.6),
            child: Container(
              padding: const EdgeInsets.all(12),
              color: Colors.black54,
              child: Text(_toast!),
            ),
          ),
        if (_computer)
          Positioned.fill(
            child: ComputerScreen(
              game: _game,
              autoSolve: bench,
              onClose: () => _setComputer(false),
            ),
          ),
      ]),
    );
  }
}

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.game) : super(repaint: game);
  final Game game;

  @override
  void paint(Canvas canvas, Size size) {
    final baked = game.baked;
    if (baked != null) {
      baked.render(canvas, size, game.cam);
    } else {
      game.renderer.render(canvas, size, game.cam, game.scene);
    }
  }

  @override
  bool shouldRepaint(_RoomPainter old) => false;
}

class _Hud extends StatelessWidget {
  const _Hud(this.game);
  final Game game;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: Colors.black54, borderRadius: BorderRadius.circular(8)),
      child: ListenableBuilder(
        listenable: Listenable.merge([game.money, game.energy, game.day]),
        builder: (_, _) => Text(
          'Gün ${game.day.value}   💰 ${game.money.value}\$   '
          '⚡ ${game.energy.value}',
          style: const TextStyle(fontSize: 15),
        ),
      ),
    );
  }
}

class _Joystick extends StatelessWidget {
  const _Joystick(this.knob);
  final Offset knob;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: Stack(children: [
        Container(
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white10,
              border: Border.all(color: Colors.white24)),
        ),
        Transform.translate(
          offset: knob,
          child: Center(
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: Colors.white38),
            ),
          ),
        ),
      ]),
    );
  }
}
