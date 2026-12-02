import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../models/app_notification.dart';

/// Сигнал из системного уведомления браузера: оболочка ещё в дереве и
/// откроет связанный объект.
final ValueNotifier<AppNotification?> notificationLaunchRequest =
    ValueNotifier<AppNotification?>(null);

void requestNotificationLaunch(AppNotification item) {
  if (!item.opensObject) return;
  notificationLaunchRequest.value = item;
}

const notificationLaunchQueryKey = 'ddt_notification';

String encodeNotificationLaunch(Map<String, dynamic> data) {
  final encoded = base64Url.encode(utf8.encode(jsonEncode(data)));
  return encoded.replaceAll('=', '');
}

Map<String, dynamic>? decodeNotificationLaunch(String raw) {
  if (raw.isEmpty) return null;
  try {
    final remainder = raw.length % 4;
    final padded = remainder == 0 ? raw : raw + ('=' * (4 - remainder));
    final decoded = jsonDecode(utf8.decode(base64Url.decode(padded)));
    if (decoded is! Map) return null;
    return Map<String, dynamic>.from(decoded);
  } on FormatException {
    return null;
  }
}
