import 'notification_sound.dart';

export 'notification_sound.dart';

class SilentNotificationSound implements NotificationSound {
  @override
  void play() {}
}

final notificationSound = SilentNotificationSound();
