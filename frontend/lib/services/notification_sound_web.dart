import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'notification_sound.dart';

export 'notification_sound.dart';

const notificationSoundAsset =
    'assets/assets/sounds/message-notification-sound.mp3';

class WebNotificationSound implements NotificationSound {
  WebNotificationSound() {
    _audio = web.HTMLAudioElement()
      ..preload = 'auto'
      ..src = notificationSoundAsset;
    _unlock = _prime.toJS;
    web.document.addEventListener('pointerdown', _unlock);
  }

  late final web.HTMLAudioElement _audio;
  late final JSFunction _unlock;
  var _armed = false;

  /// Браузер не даёт запустить звук, пока не было жеста. Первый клик
  /// готовит элемент, сами уведомления после этого уже слышны.
  void _prime(web.Event _) {
    if (_armed) return;
    _armed = true;
    web.document.removeEventListener('pointerdown', _unlock);
    _audio.muted = true;
    unawaited(
      _audio.play().toDart.then(
        (_) {
          _audio.pause();
          _audio.currentTime = 0;
          _audio.muted = false;
        },
        onError: (Object _, StackTrace _) {
          _audio.muted = false;
        },
      ),
    );
  }

  @override
  void play() {
    _audio.currentTime = 0;
    unawaited(
      _audio.play().toDart.then((_) {}, onError: (Object _, StackTrace _) {}),
    );
  }
}

final notificationSound = WebNotificationSound();
