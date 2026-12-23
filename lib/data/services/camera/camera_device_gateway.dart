import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../omr/live_frame_analyzer.dart';

/// Kamera başlatma veya erişim sırasında oluşabilecek hata türleri.
enum CameraFailureKind {
  /// Kullanıcı kamera iznini reddetti veya sistem düzeyinde kısıtlı.
  permissionDenied,

  /// Cihazda veya emülatörde kullanılabilir kamera donanımı bulunamadı.
  noCameraAvailable,

  /// Kamera donanımı başlatılamadı veya başka bir uygulama tarafından kullanılıyor.
  hardwareUnavailable,
}

/// Kullanıcıya Türkçe olarak gösterilebilecek yapılandırılmış kamera hatası.
class CameraGatewayException implements Exception {
  /// Yeni bir [CameraGatewayException.new] oluşturur.
  const CameraGatewayException({
    required this.kind,
    required this.message,
  });

  /// Hatanın kategorisi.
  final CameraFailureKind kind;

  /// Öğretmene gösterilecek anlaşılır Türkçe açıklama.
  final String message;

  @override
  String toString() => message;
}

/// `package:camera` eklentisini soyutlayarak hem gerçek cihazlarda yaşam döngüsü
/// güvenli kamera yönetimi hem de testlerde deterministik simülasyon sağlayan arayüz.
abstract interface class CameraDeviceGateway {
  /// Kameranın başarıyla başlatılıp önizlemeye hazır olup olmadığı.
  bool get isInitialized;

  /// Fener (torch) modunun şu anda açık olup olmadığı.
  bool get isTorchEnabled;

  /// Canlı kare akışının şu anda aktif olup olmadığı.
  bool get isStreamingFrames;

  /// Arka kamerayı (yoksa ilk uygun kamerayı) yüksek çözünürlükle başlatır.
  ///
  /// Başarısız olursa [CameraGatewayException] fırlatır.
  Future<void> initialize();

  /// Canlı önizleme kare akışını başlatır.
  ///
  /// [shouldSampleFrame] `false` döndürdüğünde kare kopyalanmadan atlanır;
  /// böylece ana arayüz iş parçacığında hiçbir takılma (UI jank) oluşmaz.
  Future<void> startFrameStream({
    required bool Function() shouldSampleFrame,
    required void Function(DownsampledGrayFrame frame) onFrame,
  });

  /// Aktif canlı kare akışını güvenli biçimde durdurur.
  Future<void> stopFrameStream();

  /// Fener (flaş ışığı) durumunu açıp kapatır; yeni açık/kapalı durumunu döner.
  Future<bool> toggleTorch();

  /// Tam çözünürlüklü net fotoğraf çeker ve ham dosya baytlarını döner.
  Future<Uint8List> captureHighResPhoto();

  /// Kamera önizlemesini ekranda çizen bileşeni oluşturur.
  Widget buildPreview();

  /// Kamera donanım kaynağını serbest bırakır.
  Future<void> disposeCamera();
}

/// Gerçek cihaz donanımını `package:camera` üzerinden yöneten [CameraDeviceGateway] uygulaması.
class FlutterCameraDeviceGateway implements CameraDeviceGateway {
  /// Yeni bir [FlutterCameraDeviceGateway.new] oluşturur.
  FlutterCameraDeviceGateway();

  CameraController? _controller;
  bool _isTorchEnabled = false;

  @override
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  @override
  bool get isTorchEnabled => _isTorchEnabled;

  @override
  bool get isStreamingFrames => _controller?.value.isStreamingImages ?? false;

  @override
  Future<void> initialize() async {
    await disposeCamera();

    final bool isMobileOrMacPlatform =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;

    if (!isMobileOrMacPlatform) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.noCameraAvailable,
        message:
            'Bu cihazda kullanılabilir kamera bulunamadı. Galeriden fotoğraf seçerek kağıtları okutabilirsiniz.',
      );
    }

    late final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras().timeout(const Duration(seconds: 4));
    } on CameraException catch (e) {
      throw _mapCameraException(e);
    } on PlatformException catch (e) {
      throw _mapPlatformException(e);
    } catch (_) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.hardwareUnavailable,
        message:
            'Kamera donanımı sorgulanamadı. Galeriden fotoğraf seçerek okumaya devam edebilirsiniz.',
      );
    }

    if (cameras.isEmpty) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.noCameraAvailable,
        message:
            'Bu cihazda kullanılabilir kamera bulunamadı. Galeriden fotoğraf seçerek kağıtları okutabilirsiniz.',
      );
    }

    CameraDescription selected = cameras.first;
    for (final CameraDescription cam in cameras) {
      if (cam.lensDirection == CameraLensDirection.back) {
        selected = cam;
        break;
      }
    }

    // Önce veryHigh çözünürlük denenir; emülatör veya eski cihaz desteklemezse high'a düşülür.
    final List<ResolutionPreset> presetsToTry = <ResolutionPreset>[
      ResolutionPreset.veryHigh,
      ResolutionPreset.high,
    ];

    CameraGatewayException? lastFailure;
    for (final ResolutionPreset preset in presetsToTry) {
      final CameraController candidate = CameraController(
        selected,
        preset,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );

      try {
        await candidate.initialize().timeout(const Duration(seconds: 6));
        _controller = candidate;
        _isTorchEnabled = false;

        // Odak, flaş ve JPEG kalitesi en iyi çaba (best-effort) ile yapılandırılır.
        await _configurePostInitDefaults(candidate);
        return;
      } on CameraException catch (e) {
        await _safeDisposeController(candidate);
        final CameraGatewayException mapped = _mapCameraException(e);
        if (mapped.kind == CameraFailureKind.permissionDenied) {
          throw mapped;
        }
        lastFailure = mapped;
      } on PlatformException catch (e) {
        await _safeDisposeController(candidate);
        final CameraGatewayException mapped = _mapPlatformException(e);
        if (mapped.kind == CameraFailureKind.permissionDenied) {
          throw mapped;
        }
        lastFailure = mapped;
      } catch (_) {
        await _safeDisposeController(candidate);
        lastFailure = const CameraGatewayException(
          kind: CameraFailureKind.hardwareUnavailable,
          message:
              'Kamera başlatılamadı. Emülatör veya kamera donanımı yanıt vermiyor; galeriden seçim yapabilirsiniz.',
        );
      }
    }

    throw lastFailure ??
        const CameraGatewayException(
          kind: CameraFailureKind.hardwareUnavailable,
          message:
              'Kamera başlatılamadı. Galeriden fotoğraf seçerek devam edebilirsiniz.',
        );
  }

  Future<void> _configurePostInitDefaults(CameraController controller) async {
    try {
      await controller.setFlashMode(FlashMode.off);
    } catch (_) {
      // Flaş donanımı olmayan tablet/emülatörlerde sessizce yoksayılır.
    }
    try {
      await controller.setFocusMode(FocusMode.auto);
    } catch (_) {
      // Sabit odaklı kameralarda sessizce yoksayılır.
    }
    try {
      await controller.setJpegImageQuality(98);
    } catch (_) {
      // Platform desteklemiyorsa sessizce yoksayılır.
    }
  }

  @override
  Future<void> startFrameStream({
    required bool Function() shouldSampleFrame,
    required void Function(DownsampledGrayFrame frame) onFrame,
  }) async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isStreamingImages) return;
    if (!controller.supportsImageStreaming()) return;

    try {
      await controller.startImageStream((CameraImage image) {
        if (!shouldSampleFrame()) return;
        final DownsampledGrayFrame? extracted =
            DownsampledGrayFrame.fromCameraImage(image);
        if (extracted != null) {
          onFrame(extracted);
        }
      });
    } catch (_) {
      // Görüntü akışını desteklemeyen nadir cihazlarda manuel çekim çalışmaya devam eder.
    }
  }

  @override
  Future<void> stopFrameStream() async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!controller.value.isStreamingImages) return;

    try {
      await controller.stopImageStream();
    } catch (_) {
      // Durdurma sırasında oluşabilecek yarış koşulları yutulur.
    }
  }

  @override
  Future<bool> toggleTorch() async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return false;
    }

    final FlashMode targetMode = _isTorchEnabled
        ? FlashMode.off
        : FlashMode.torch;
    try {
      await controller.setFlashMode(targetMode);
      _isTorchEnabled = targetMode == FlashMode.torch;
      return _isTorchEnabled;
    } catch (_) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.hardwareUnavailable,
        message: 'Bu cihazda fener özelliği desteklenmiyor.',
      );
    }
  }

  @override
  Future<Uint8List> captureHighResPhoto() async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.hardwareUnavailable,
        message: 'Kamera henüz hazır değil.',
      );
    }

    await stopFrameStream();

    try {
      final XFile captured = await controller.takePicture();
      return await captured.readAsBytes();
    } on CameraException catch (e) {
      throw _mapCameraException(e);
    } catch (_) {
      throw const CameraGatewayException(
        kind: CameraFailureKind.hardwareUnavailable,
        message: 'Fotoğraf çekilirken bir sorun oluştu. Lütfen tekrar deneyin.',
      );
    }
  }

  @override
  Widget buildPreview() {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return Center(child: CameraPreview(controller));
  }

  @override
  Future<void> disposeCamera() async {
    final CameraController? existing = _controller;
    _controller = null;
    _isTorchEnabled = false;
    if (existing != null) {
      await _safeDisposeController(existing);
    }
  }

  Future<void> _safeDisposeController(CameraController controller) async {
    try {
      if (controller.value.isInitialized &&
          controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (_) {}
    try {
      await controller.dispose();
    } catch (_) {}
  }

  CameraGatewayException _mapCameraException(CameraException e) {
    final String codeLower = e.code.toLowerCase();
    if (codeLower.contains('denied') ||
        codeLower.contains('restricted') ||
        codeLower.contains('permission')) {
      return const CameraGatewayException(
        kind: CameraFailureKind.permissionDenied,
        message:
            'Kamera izni verilmedi. Cihaz ayarlarından kamera iznini açabilir veya galeriden fotoğraf seçerek devam edebilirsiniz.',
      );
    }
    return const CameraGatewayException(
      kind: CameraFailureKind.hardwareUnavailable,
      message:
          'Kameraya şu anda ulaşılamıyor. Emülatör veya kamera donanımı kullanılamıyor olabilir; galeriden fotoğraf seçebilirsiniz.',
    );
  }

  CameraGatewayException _mapPlatformException(PlatformException e) {
    final String codeLower = e.code.toLowerCase();
    if (codeLower.contains('denied') ||
        codeLower.contains('restricted') ||
        codeLower.contains('permission')) {
      return const CameraGatewayException(
        kind: CameraFailureKind.permissionDenied,
        message:
            'Kamera izni verilmedi. Cihaz ayarlarından kamera iznini açabilir veya galeriden fotoğraf seçerek devam edebilirsiniz.',
      );
    }
    return const CameraGatewayException(
      kind: CameraFailureKind.hardwareUnavailable,
      message:
          'Kameraya erişilirken bir donanım hatası oluştu. Galeriden fotoğraf seçerek devam edebilirsiniz.',
    );
  }
}
