import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import 'page_image.dart';

/// État de la caméra en direct.
enum CamStatus { starting, live, off }

/// Caméra arrière ouverte dès l'arrivée ; `off` si refusée ou absente.
class LiveCamera extends ChangeNotifier {
  CameraController? _controller;
  CamStatus _status = CamStatus.starting;
  bool _disposed = false;

  /// Contrôleur pour l'aperçu (non null quand `status == live`).
  CameraController? get controller => _controller;

  /// État courant.
  CamStatus get status => _status;

  /// Ouvre la caméra arrière en haute résolution (1280 px, sous la limite de 1600).
  Future<void> open() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return _set(CamStatus.off);
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await c.initialize();
      if (_disposed) {
        await c.dispose();
        return;
      }
      _controller = c;
      _set(CamStatus.live);
    } catch (_) {
      _set(CamStatus.off);
    }
  }

  /// Prend la photo (JPEG) de ce que montre l'aperçu, ou null si échec.
  Future<Uint8List?> capture() async {
    final c = _controller;
    if (_status != CamStatus.live || c == null || c.value.isTakingPicture) return null;
    try {
      return await resizeJpegOffThread(await (await c.takePicture()).readAsBytes());
    } catch (_) {
      return null;
    }
  }

  /// Coupe la caméra (le voyant s'éteint) sans fermer l'écran.
  void stop() {
    _controller?.dispose();
    _controller = null;
    _set(CamStatus.off);
  }

  void _set(CamStatus s) {
    if (_disposed) return;
    _status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}
