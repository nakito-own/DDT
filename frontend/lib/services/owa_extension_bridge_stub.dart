import 'package:flutter/foundation.dart';

/// Native / non-web builds have no Chrome extension bridge.
class OwaExtensionBridge {
  OwaExtensionBridge._();

  bool get isSupported => false;

  final ValueNotifier<bool?> availability = ValueNotifier<bool?>(false);

  Future<bool> isAvailable({bool force = false}) async => false;

  Future<void> login({
    required String username,
    required String password,
    required String email,
  }) async {
    throw UnsupportedError('OWA extension bridge is web-only');
  }

  Future<Map<String, dynamic>> callService({
    required String action,
    required Map<String, dynamic> body,
  }) async {
    throw UnsupportedError('OWA extension bridge is web-only');
  }

  Future<dynamic> callServiceJson({
    required String action,
    required Map<String, dynamic> body,
  }) async {
    throw UnsupportedError('OWA extension bridge is web-only');
  }

  Future<Uint8List?> fetchPersonaPhoto({
    required String email,
    required String personId,
    String? adObjectId,
    String size = 'HR96x96',
  }) async {
    throw UnsupportedError('OWA extension bridge is web-only');
  }

  Future<Map<String, dynamic>> owaHttp({
    required String method,
    required String path,
    Object? body,
    String? action,
    String responseType = 'text',
  }) async {
    throw UnsupportedError('OWA extension bridge is web-only');
  }

  Future<void> logout() async {}
}

final owaExtensionBridge = OwaExtensionBridge._();
