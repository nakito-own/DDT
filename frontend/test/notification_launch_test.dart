import 'package:ddt_frontend/models/app_notification.dart';
import 'package:ddt_frontend/utils/notification_launch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('launch payload round-trips through the url encoding', () {
    final notification = AppNotification(
      id: 'n1',
      category: AppNotificationCategory.taskAssigned,
      title: 'Новая задача',
      body: 'A' * 400,
      timestamp: DateTime.utc(2026, 12, 2, 9, 30),
      itemId: 'TASK-1',
      targetKind: 'task',
      taskKey: 'TASK-1',
      spaceKey: 'SPACE',
      focusAt: DateTime.utc(2026, 12, 3, 10),
      matchSubject: 'Тема',
    );

    final decoded = decodeNotificationLaunch(
      encodeNotificationLaunch(notification.toLaunchJson()),
    );

    expect(decoded, isNotNull);
    final restored = AppNotification.fromJson(decoded!);
    expect(restored.id, notification.id);
    expect(restored.category, AppNotificationCategory.taskAssigned);
    expect(restored.body.length, 240);
    expect(restored.taskKey, 'TASK-1');
    expect(restored.spaceKey, 'SPACE');
    expect(restored.focusAt, DateTime.utc(2026, 12, 3, 10));
    expect(restored.matchSubject, 'Тема');
    expect(restored.opensObject, isTrue);
  });

  test('broken launch payload is ignored', () {
    expect(decodeNotificationLaunch('@@@'), isNull);
    expect(decodeNotificationLaunch(''), isNull);
  });
}
