import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../engine/baked_mesh.dart';
import '../engine/renderer.dart';

enum Spot { none, computer, bed }

class _Box {
  const _Box(this.x0, this.z0, this.x1, this.z1);
  final double x0, z0, x1, z1;
}

/// Oyunun bütün durumu: oyuncu, oda, para, enerji.
class Game extends ChangeNotifier {
  Game({this.autopilot = false}) {
    cam
      ..x = 3
      ..z = 3.6
      ..pitch = -0.12;
    _buildRoom();
  }

  static const roomW = 6.0, roomD = 5.0, roomH = 3.0, radius = 0.3;
  static const speed = 2.2;

  final bool autopilot;
  final cam = Camera();
  final scene = Scene();
  late final renderer = Renderer(scene.faces.length);

  /// Sanal joystick: x sağ, y aşağı (-1..1).
  Offset move = Offset.zero;

  final money = ValueNotifier<int>(0);
  final energy = ValueNotifier<int>(100);
  final day = ValueNotifier<int>(1);
  final spot = ValueNotifier<Spot>(Spot.none);

  /// Pişirilmiş oda (assets/room_mesh.bin). Yüklenene kadar basit oda çizilir.
  BakedMesh? baked;

  // tools/build_room.py'deki yerleşimle aynı.
  static const _obstacles = [
    _Box(2.0, 0.0, 4.0, 1.0), // masa
    _Box(5.05, 3.0, 6.0, 5.0), // yatak
    _Box(0.0, 2.1, 0.9, 3.9), // kanepe
    _Box(0.1, 4.0, 0.7, 4.6), // sehpa
    _Box(2.7, 4.5, 3.7, 5.0), // raf
    _Box(0.55, 0.45, 1.45, 1.35), // koltuk
    _Box(5.3, 0.2, 5.8, 0.7), // kutular
  ];

  void look(double dx, double dy) {
    cam.yaw += dx * 0.005;
    cam.pitch = (cam.pitch - dy * 0.005).clamp(-1.2, 1.2);
  }

  void update(double dt) {
    if (autopilot) {
      cam.yaw += 0.5 * dt;
      move = const Offset(0, -0.6);
    }
    final fwd = -move.dy, side = move.dx;
    final s = math.sin(cam.yaw), c = math.cos(cam.yaw);
    cam.x += (s * fwd + c * side) * speed * dt;
    cam.z += (-c * fwd + s * side) * speed * dt;
    _collide();

    final dCx = cam.x - 3.0, dCz = cam.z - 1.2;
    if (dCx * dCx + dCz * dCz < 1.3 * 1.3) {
      spot.value = Spot.computer;
    } else if (cam.x > 4.4 && cam.z > 2.6) {
      spot.value = Spot.bed;
    } else {
      spot.value = Spot.none;
    }
    notifyListeners();
  }

  void _collide() {
    cam.x = cam.x.clamp(radius, roomW - radius);
    cam.z = cam.z.clamp(radius, roomD - radius);
    for (final b in _obstacles) {
      final x0 = b.x0 - radius, x1 = b.x1 + radius;
      final z0 = b.z0 - radius, z1 = b.z1 + radius;
      if (cam.x <= x0 || cam.x >= x1 || cam.z <= z0 || cam.z >= z1) continue;
      // En kısa yoldan dışarı it.
      final pushes = [cam.x - x0, x1 - cam.x, cam.z - z0, z1 - cam.z];
      final m = pushes.reduce(math.min);
      if (m == pushes[0]) {
        cam.x = x0;
      } else if (m == pushes[1]) {
        cam.x = x1;
      } else if (m == pushes[2]) {
        cam.z = z0;
      } else {
        cam.z = z1;
      }
    }
  }

  /// Doğru çözülen bug: para kazandırır, enerji harcatır.
  void solved(int reward) {
    money.value += reward;
    energy.value = math.max(0, energy.value - 10);
  }

  void mistake() => energy.value = math.max(0, energy.value - 5);

  void sleep() {
    energy.value = 100;
    day.value++;
  }

  void _buildRoom() {
    const w = roomW, d = roomD, h = roomH;
    // Dama desenli zemin.
    for (var x = 0; x < w; x++) {
      for (var z = 0; z < d; z++) {
        final dark = (x + z).isEven;
        final x0 = x.toDouble(), z0 = z.toDouble();
        scene.quad([x0, 0, z0, x0 + 1, 0, z0, x0 + 1, 0, z0 + 1, x0, 0, z0 + 1],
            0, 1, 0, dark ? const Color(0xFF8A6A4F) : const Color(0xFF9C7A5C),
            layer: 0);
      }
    }
    const wall = Color(0xFFB8C4D6);
    scene
      ..quad([0, h, 0, 0, h, d, w, h, d, w, h, 0], 0, -1, 0,
          const Color(0xFFE6E8EC), layer: 0)
      ..quad([0, 0, 0, w, 0, 0, w, h, 0, 0, h, 0], 0, 0, 1, wall, layer: 0)
      ..quad([0, 0, d, 0, h, d, w, h, d, w, 0, d], 0, 0, -1, wall, layer: 0)
      ..quad([0, 0, 0, 0, h, 0, 0, h, d, 0, 0, d], 1, 0, 0, wall, layer: 0)
      ..quad([w, 0, 0, w, 0, d, w, h, d, w, h, 0], -1, 0, 0, wall, layer: 0)
      // Pencere, kapı, poster.
      ..quad([0.01, 1, 1.5, 0.01, 2.2, 1.5, 0.01, 2.2, 3.5, 0.01, 1, 3.5], 1,
          0, 0, const Color(0xFF9FD3F5), layer: 1, emissive: true)
      ..quad([0.6, 0, 4.99, 0.6, 2.1, 4.99, 1.6, 2.1, 4.99, 1.6, 0, 4.99], 0,
          0, -1, const Color(0xFF6B4A32), layer: 1)
      ..quad([4.5, 1.4, 0.01, 5.5, 1.4, 0.01, 5.5, 2.2, 0.01, 4.5, 2.2, 0.01],
          0, 0, 1, const Color(0xFFE0565B), layer: 1);

    // Masa.
    const wood = Color(0xFF5B4636), metal = Color(0xFF2F3440);
    scene.box(2.0, 0.70, 0.0, 4.0, 0.75, 0.8, wood, bottom: true);
    for (final (x, z) in [(2.05, 0.05), (3.9, 0.05), (2.05, 0.7), (3.9, 0.7)]) {
      scene.box(x, 0, z, x + 0.05, 0.70, z + 0.05, metal);
    }
    // Monitör, ayak, klavye.
    scene
      ..box(2.6, 0.90, 0.15, 3.4, 1.40, 0.22, const Color(0xFF1C1F26))
      ..box(2.95, 0.75, 0.15, 3.05, 0.90, 0.20, metal)
      ..quad([2.65, 0.93, 0.221, 3.35, 0.93, 0.221, 3.35, 1.37, 0.221, 2.65,
          1.37, 0.221], 0, 0, 1, const Color(0xFF3FA9F5), emissive: true)
      ..box(2.7, 0.75, 0.35, 3.3, 0.78, 0.5, const Color(0xFF2A2D35));
    // Sandalye.
    const chair = Color(0xFF3B5BA5);
    scene
      ..box(2.7, 0.45, 1.0, 3.3, 0.5, 1.5, chair)
      ..box(2.7, 0.5, 1.45, 3.3, 1.1, 1.5, chair)
      ..box(2.97, 0, 1.22, 3.03, 0.45, 1.28, metal);
    // Yatak.
    scene
      ..box(4.0, 0, 3.0, 6.0, 0.45, 5.0, const Color(0xFFEDEDED))
      ..box(4.0, 0.45, 3.0, 5.3, 0.52, 5.0, const Color(0xFF7E57C2))
      ..box(5.4, 0.45, 3.2, 5.9, 0.6, 4.8, const Color(0xFFFFFFFF));
    // Saksı.
    scene
      ..box(0.3, 0, 0.3, 0.7, 0.4, 0.7, const Color(0xFFB5652B))
      ..box(0.35, 0.4, 0.35, 0.65, 1.0, 0.65, const Color(0xFF4CAF50));
  }
}
