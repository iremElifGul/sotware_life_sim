// Gerçekçi oda: Filament (thermion) ile assets/room.glb çizilir.
// Motor açılamazsa basit Canvas çiziciye düşer, uygulama çökmez.
// ignore_for_file: implementation_imports
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:thermion_dart/src/filament/src/implementation/ffi_filament_app.dart';
import 'package:thermion_dart/src/filament/src/implementation/ffi_indirect_light.dart';
import 'package:thermion_flutter/thermion_flutter.dart';

import '../game/game.dart';

class RoomView extends StatefulWidget {
  const RoomView({super.key, required this.game, required this.fallback});
  final Game game;

  /// Filament açılamazsa gösterilecek çizim.
  final Widget fallback;

  @override
  State<RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends State<RoomView> {
  ThermionViewer? _viewer;
  Camera? _camera;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final v = await ThermionFlutterPlugin.createViewer();
      await v.loadGltf('asset://assets/room.glb');

      final sh = (jsonDecode(await rootBundle.loadString('assets/ibl_sh.json'))
              as List)
          .expand((c) => (c as List).cast<num>())
          .map((n) => n.toDouble())
          .toList();
      final ibl = await FFIIndirectLight.fromIrradianceHarmonics(
          v.app as FFIFilamentApp, Float32List.fromList(sh),
          intensity: 9000);
      await (v as ThermionViewerFFI).scene.setIndirectLight(ibl);

      await v.setBackgroundColor(0, 0, 0, 1);
      await v.setPostProcessing(true);
      await v.setAntiAliasing(false, true, false); // FXAA: ucuz
      await v.setShadowsEnabled(false);
      await v.setFrameRate(60);

      final cam = await v.getActiveCamera();
      await cam.setExposure(2.8, 1 / 60, 800); // iç mekân pozlaması
      await v.setRendering(true);
      _camera = cam;
      if (mounted) setState(() => _viewer = v);
      widget.game.addListener(_sync);
      _sync();
    } catch (e, s) {
      debugPrint('Filament açılamadı, basit çiziciye geçiliyor: $e\n$s');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Oyuncu kamerasını Filament kamerasına aktarır. Önceki çağrı bitmeden
  /// yenisini göndermez, böylece kuyruk birikmez.
  Future<void> _sync() async {
    final cam = _camera;
    if (cam == null || _busy) return;
    _busy = true;
    final c = widget.game.cam;
    final cp = math.cos(c.pitch);
    final dir = Vector3(math.sin(c.yaw) * cp, math.sin(c.pitch),
        -math.cos(c.yaw) * cp);
    final pos = Vector3(c.x, c.y, c.z);
    try {
      await cam.lookAt(pos, focus: pos + dir, up: Vector3(0, 1, 0));
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    widget.game.removeListener(_sync);
    _viewer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback;
    final v = _viewer;
    if (v == null) {
      return const ColoredBox(
          color: Colors.black,
          child: Center(child: CircularProgressIndicator()));
    }
    return ThermionWidget(viewer: v);
  }
}
