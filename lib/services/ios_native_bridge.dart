import 'package:flutter/services.dart';

class IosNativeBridge {
  static const MethodChannel _channel = MethodChannel('catatuang/native');

  /// Opens iOS camera or photo library and runs on-device Apple Vision OCR.
  /// Returns null if user canceled.
  static Future<String?> scanReceipt({required String source}) async {
    try {
      final result = await _channel.invokeMethod<String>(
        'scanReceipt',
        {'source': source},
      );
      return result;
    } on MissingPluginException {
      throw const NativeBridgeUnavailableException(
        'Kamera/Vision OCR native hanya aktif saat aplikasi dijalankan di iPhone.',
      );
    } on PlatformException catch (e) {
      throw NativeBridgeException(e.message ?? 'Gagal membaca nota.');
    }
  }

  /// Launches iOS ASWebAuthenticationSession for Google Sign-In handoff.
  static Future<String?> startWebAuth({
    required String url,
    String callbackScheme = 'catatuang',
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'startWebAuth',
        {
          'url': url,
          'callbackScheme': callbackScheme,
        },
      );
    } on MissingPluginException {
      throw const NativeBridgeUnavailableException(
        'Login Google via Safari Sheet aktif saat dijalankan di iPhone.',
      );
    } on PlatformException catch (e) {
      throw NativeBridgeException(e.message ?? 'Gagal masuk dengan Google.');
    }
  }
}

class NativeBridgeUnavailableException implements Exception {
  const NativeBridgeUnavailableException(this.message);
  final String message;

  @override
  String toString() => message;
}

class NativeBridgeException implements Exception {
  const NativeBridgeException(this.message);
  final String message;

  @override
  String toString() => message;
}
