class BrowserNotificationService {
  static const unsupportedPermission = 'unsupported';

  bool get isSupported => false;

  String get permission => 'denied';

  Future<String> requestPermission() async => unsupportedPermission;

  void show({
    required String title,
    required String body,
    String? tag,
    DateTime? timestamp,
    Map<String, dynamic>? data,
    bool opensObject = false,
  }) {}
}

final browserNotificationService = BrowserNotificationService();
