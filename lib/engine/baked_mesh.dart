// Işığı Blender'da pişirilmiş odayı (assets/room_mesh.bin + room_bake.webp)
// tek bir dokulu drawVertices çağrısıyla çizer. Hiçbir ışık hesabı yapmaz;
// derinlik sıralaması kova sıralamasıyla O(n), kare başına bellek ayırmaz.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'renderer.dart' show Camera;

class BakedMesh {
  BakedMesh._(this.image, this._p, this._uv, this.triCount)
      : _cx = Float32List(triCount * 3),
        _cy = Float32List(triCount * 3),
        _cz = Float32List(triCount * 3),
        _next = Int32List(triCount),
        _pos = Float32List(triCount * 12 * 2),
        _tex = Float32List(triCount * 12 * 2) {
    _paint.shader = ui.ImageShader(
        image, TileMode.clamp, TileMode.clamp, Matrix4Identity.storage,
        filterQuality: FilterQuality.low);
  }

  static Future<BakedMesh> load() async {
    final bytes = (await rootBundle.load('assets/room_mesh.bin'));
    final codec = await ui.instantiateImageCodec(
        (await rootBundle.load('assets/room_bake.webp')).buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final (p, uv, n) = _subdivide(bytes, image.width.toDouble(),
        image.height.toDouble());
    return BakedMesh._(image, p, uv, n);
  }

  /// Büyük üçgenleri böler: doku afin çizildiği için duvar gibi büyük
  /// yüzeylerde kayma olmasın.
  static (Float32List, Float32List, int) _subdivide(
      ByteData data, double w, double h) {
    const maxEdge = 0.6;
    final n = data.getUint32(0, Endian.little);
    final p = <double>[], uv = <double>[];
    void tri(List<double> a, List<double> b, List<double> c) {
      double d(List<double> x, List<double> y) => math.sqrt(
          math.pow(x[0] - y[0], 2) +
              math.pow(x[1] - y[1], 2) +
              math.pow(x[2] - y[2], 2));
      List<double> mid(List<double> x, List<double> y) =>
          List.generate(5, (i) => (x[i] + y[i]) / 2);
      final ab = d(a, b), bc = d(b, c), ca = d(c, a);
      final m = math.max(ab, math.max(bc, ca));
      if (m > maxEdge) {
        if (m == ab) {
          final k = mid(a, b);
          tri(a, k, c);
          tri(k, b, c);
        } else if (m == bc) {
          final k = mid(b, c);
          tri(a, b, k);
          tri(a, k, c);
        } else {
          final k = mid(c, a);
          tri(a, b, k);
          tri(k, b, c);
        }
        return;
      }
      for (final v in [a, b, c]) {
        p.addAll([v[0], v[1], v[2]]);
        uv.addAll([v[3] * w, v[4] * h]);
      }
    }

    var o = 4;
    List<double> vert() {
      final v = List.generate(5, (i) => data.getFloat32(o + i * 4, Endian.little));
      o += 20;
      return v;
    }

    for (var i = 0; i < n; i++) {
      tri(vert(), vert(), vert());
    }
    return (Float32List.fromList(p), Float32List.fromList(uv), p.length ~/ 9);
  }

  /// Arka yüz testinin yönü (kamera uzayı solak olduğu için -1).
  static const cullSign = 1.0;
  static const _near = 0.05, _buckets = 2048, _maxDepth = 12.0;
  final ui.Image image;
  final Float32List _p, _uv;
  final int triCount;
  final Float32List _cx, _cy, _cz, _pos, _tex;
  final Int32List _next;
  final _head = Int32List(_buckets);
  final _paint = Paint();
  // Kırpma için geçici diziler (en fazla 4 köşe).
  final _qx = Float64List(4), _qy = Float64List(4), _qz = Float64List(4);
  final _qu = Float64List(4), _qv = Float64List(4);

  void render(Canvas canvas, Size size, Camera cam) {
    final sinY = math.sin(cam.yaw), cosY = math.cos(cam.yaw);
    final sinP = math.sin(cam.pitch), cosP = math.cos(cam.pitch);
    final f = size.height / 2 / math.tan(cam.fovY / 2);
    final hw = size.width / 2, hh = size.height / 2;

    // 1) Kamera uzayına çevir.
    for (var i = 0; i < triCount * 3; i++) {
      final wx = _p[i * 3] - cam.x, wy = _p[i * 3 + 1] - cam.y;
      final wz = _p[i * 3 + 2] - cam.z;
      final fz = wx * sinY - wz * cosY;
      _cx[i] = wx * cosY + wz * sinY;
      _cy[i] = wy * cosP - fz * sinP;
      _cz[i] = wy * sinP + fz * cosP;
    }

    // 2) Görünenleri derinlik kovalarına koy (uzak kova önce çizilecek).
    _head.fillRange(0, _buckets, -1);
    for (var t = 0; t < triCount; t++) {
      final a = t * 3;
      final z0 = _cz[a], z1 = _cz[a + 1], z2 = _cz[a + 2];
      if (z0 < _near && z1 < _near && z2 < _near) continue;
      // Kamera konumundan bakınca arka yüz mü? (dünya uzayında, ucuz)
      final ax = _cx[a], ay = _cy[a];
      final e1x = _cx[a + 1] - ax, e1y = _cy[a + 1] - ay, e1z = z1 - z0;
      final e2x = _cx[a + 2] - ax, e2y = _cy[a + 2] - ay, e2z = z2 - z0;
      final nx = e1y * e2z - e1z * e2y;
      final ny = e1z * e2x - e1x * e2z;
      final nz = e1x * e2y - e1y * e2x;
      if (cullSign != 0 && cullSign * (nx * ax + ny * ay + nz * z0) >= 0) continue;
      final z = (z0 + z1 + z2) / 3;
      var b = (z / _maxDepth * (_buckets - 1)).toInt();
      if (b >= _buckets) b = _buckets - 1;
      if (b < 0) b = 0;
      _next[t] = _head[b];
      _head[b] = t;
    }

    // 3) Uzaktan yakına doldur.
    var v = 0;
    for (var b = _buckets - 1; b >= 0; b--) {
      for (var t = _head[b]; t != -1; t = _next[t]) {
        final a = t * 3;
        var n = 0;
        for (var k = 0; k < 3; k++) {
          final i = a + k, j = a + (k + 1) % 3;
          final inI = _cz[i] >= _near, inJ = _cz[j] >= _near;
          if (inI) {
            _qx[n] = _cx[i];
            _qy[n] = _cy[i];
            _qz[n] = _cz[i];
            _qu[n] = _uv[i * 2];
            _qv[n] = _uv[i * 2 + 1];
            n++;
          }
          if (inI != inJ) {
            final s = (_near - _cz[i]) / (_cz[j] - _cz[i]);
            _qx[n] = _cx[i] + (_cx[j] - _cx[i]) * s;
            _qy[n] = _cy[i] + (_cy[j] - _cy[i]) * s;
            _qz[n] = _near;
            _qu[n] = _uv[i * 2] + (_uv[j * 2] - _uv[i * 2]) * s;
            _qv[n] = _uv[i * 2 + 1] + (_uv[j * 2 + 1] - _uv[i * 2 + 1]) * s;
            n++;
          }
        }
        for (var k = 1; k < n - 1; k++) {
          v = _emit(v, 0, hw, hh, f);
          v = _emit(v, k, hw, hh, f);
          v = _emit(v, k + 1, hw, hh, f);
        }
      }
    }
    if (v == 0) return;
    _draw(canvas, v);
  }

  int _emit(int v, int q, double hw, double hh, double f) {
    _pos[v * 2] = hw + _qx[q] / _qz[q] * f;
    _pos[v * 2 + 1] = hh - _qy[q] / _qz[q] * f;
    _tex[v * 2] = _qu[q];
    _tex[v * 2 + 1] = _qv[q];
    return v + 1;
  }

  /// Motor tek çağrıda 65535'ten fazla köşeyi düşürüyor; parçalara böl.
  void _draw(Canvas canvas, int v) {
    const chunk = 60000; // 3'ün katı
    for (var s = 0; s < v; s += chunk) {
      final e = math.min(v, s + chunk);
      final vertices = ui.Vertices.raw(
        VertexMode.triangles,
        Float32List.sublistView(_pos, s * 2, e * 2),
        textureCoordinates: Float32List.sublistView(_tex, s * 2, e * 2),
      );
      canvas.drawVertices(vertices, BlendMode.srcOver, _paint);
      vertices.dispose();
    }
  }
}

class Matrix4Identity {
  static final storage = Float64List.fromList(
      [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}
