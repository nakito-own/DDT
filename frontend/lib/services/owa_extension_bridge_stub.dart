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

  Future<void> logout() async {}
}

final owaExtensionBridge = OwaExtensionBridge._();
