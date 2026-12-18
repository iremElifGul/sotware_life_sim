// Küçük, bağımlılıksız 3D çizici: düz renkli dörtgenler, tek bir
// Canvas.drawVertices çağrısıyla çizilir. Odadaki birkaç yüz yüzey için
// telefonda çok hafiftir; her karede yeni bellek ayırmaz.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

class Face {
  Face(this.p, this.nx, this.ny, this.nz, Color color,
      {this.layer = 2, bool emissive = false})
      : cx = (p[0] + p[3] + p[6] + p[9]) / 4,
        cy = (p[1] + p[4] + p[7] + p[10]) / 4,
        cz = (p[2] + p[5] + p[8] + p[11]) / 4 {
    // Işık yüzeye göre sabit olduğu için bir kere hesaplanır.
    const lx = 0.35, ly = 0.85, lz = 0.40;
    final shade = emissive
        ? 1.0
        : 0.55 + 0.45 * math.max(0.0, nx * lx + ny * ly + nz * lz).clamp(0.0, 1.0);
    r = color.r * 255 * shade;
    g = color.g * 255 * shade;
    b = color.b * 255 * shade;
  }

  /// 4 köşe × (x, y, z).
  final List<double> p;
  final double nx, ny, nz;
  final double cx, cy, cz;

  /// 0: duvar/zemin, 1: duvardaki çıkartmalar, 2: eşyalar. Oyuncu odanın
  /// içinde olduğundan alt katman her zaman üst katmanın arkasında kalır.
  final int layer;
  late final double r, g, b;
}

class Scene {
  final faces = <Face>[];

  void quad(List<double> pts, double nx, double ny, double nz, Color c,
      {int layer = 2, bool emissive = false}) {
    faces.add(Face(pts, nx, ny, nz, c, layer: layer, emissive: emissive));
  }

  void box(double x0, double y0, double z0, double x1, double y1, double z1,
      Color c,
      {bool bottom = false}) {
    quad([x1, y0, z0, x1, y1, z0, x1, y1, z1, x1, y0, z1], 1, 0, 0, c);
    quad([x0, y0, z0, x0, y0, z1, x0, y1, z1, x0, y1, z0], -1, 0, 0, c);
    quad([x0, y1, z0, x0, y1, z1, x1, y1, z1, x1, y1, z0], 0, 1, 0, c);
    if (bottom) {
      quad([x0, y0, z0, x1, y0, z0, x1, y0, z1, x0, y0, z1], 0, -1, 0, c);
    }
    quad([x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1], 0, 0, 1, c);
    quad([x0, y0, z0, x0, y1, z0, x1, y1, z0, x1, y0, z0], 0, 0, -1, c);
  }
}

class Camera {
  double x = 0, y = 1.6, z = 0;

  /// yaw 0: -z yönüne bakar. pitch > 0: yukarı bakar.
  double yaw = 0, pitch = 0;
  double fovY = 70 * math.pi / 180;
}

class _Poly {
  final xy = Float64List(16);
  int n = 0;
  double depth = 0;
  int layer = 0;
  int color = 0;
}

class Renderer {
  Renderer(int maxFaces)
      : _pool = List.generate(maxFaces, (_) => _Poly()),
        _pos = Float32List(maxFaces * 9 * 2),
        _col = Int32List(maxFaces * 9);

  static const _near = 0.05;
  final List<_Poly> _pool;
  final _active = <_Poly>[];
  final Float32List _pos;
  final Int32List _col;
  final _ax = Float64List(8), _ay = Float64List(8), _az = Float64List(8);
  final _bx = Float64List(8), _by = Float64List(8), _bz = Float64List(8);
  final _paint = Paint();

  static int _cmp(_Poly a, _Poly b) =>
      a.layer != b.layer ? a.layer - b.layer : b.depth.compareTo(a.depth);

  void render(Canvas canvas, Size size, Camera cam, Scene scene) {
    final sinY = math.sin(cam.yaw), cosY = math.cos(cam.yaw);
    final sinP = math.sin(cam.pitch), cosP = math.cos(cam.pitch);
    final f = size.height / 2 / math.tan(cam.fovY / 2);
    final hw = size.width / 2, hh = size.height / 2;

    _active.clear();
    var used = 0;
    for (final face in scene.faces) {
      final dx = face.cx - cam.x, dy = face.cy - cam.y, dz = face.cz - cam.z;
      if (face.nx * dx + face.ny * dy + face.nz * dz >= 0) continue; // arka yüz

      final p = face.p;
      for (var i = 0; i < 4; i++) {
        final wx = p[i * 3] - cam.x, wy = p[i * 3 + 1] - cam.y;
        final wz = p[i * 3 + 2] - cam.z;
        final fz = wx * sinY - wz * cosY;
        _ax[i] = wx * cosY + wz * sinY;
        _ay[i] = wy * cosP - fz * sinP;
        _az[i] = wy * sinP + fz * cosP;
      }
      final n = _clip(4);
      if (n < 3) continue;

      final poly = _pool[used++];
      var depth = 0.0;
      for (var i = 0; i < n; i++) {
        poly.xy[i * 2] = hw + _bx[i] / _bz[i] * f;
        poly.xy[i * 2 + 1] = hh - _by[i] / _bz[i] * f;
        depth += _bz[i];
      }
      poly
        ..n = n
        ..depth = depth / n
        ..layer = face.layer;

      final dist = math.sqrt(dx * dx + dy * dy + dz * dz);
      final fog = (1.05 - dist / 16).clamp(0.6, 1.0);
      poly.color = 0xFF000000 |
          ((face.r * fog).toInt() << 16) |
          ((face.g * fog).toInt() << 8) |
          (face.b * fog).toInt();
      _active.add(poly);
    }

    _active.sort(_cmp);

    var v = 0;
    for (final poly in _active) {
      for (var i = 1; i < poly.n - 1; i++) {
        v = _put(v, poly, 0);
        v = _put(v, poly, i);
        v = _put(v, poly, i + 1);
      }
    }
    if (v == 0) return;
    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_pos, 0, v * 2),
      colors: Int32List.sublistView(_col, 0, v),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
  }

  int _put(int v, _Poly poly, int k) {
    _pos[v * 2] = poly.xy[k * 2];
    _pos[v * 2 + 1] = poly.xy[k * 2 + 1];
    _col[v] = poly.color;
    return v + 1;
  }

  /// Kameranın hemen önündeki düzleme göre kırpar (a -> b).
  int _clip(int n) {
    var m = 0;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final inI = _az[i] >= _near, inJ = _az[j] >= _near;
      if (inI) {
        _bx[m] = _ax[i];
        _by[m] = _ay[i];
        _bz[m] = _az[i];
        m++;
      }
      if (inI != inJ) {
        final t = (_near - _az[i]) / (_az[j] - _az[i]);
        _bx[m] = _ax[i] + (_ax[j] - _ax[i]) * t;
        _by[m] = _ay[i] + (_ay[j] - _ay[i]) * t;
        _bz[m] = _near;
        m++;
      }
    }
    return m;
  }
}
