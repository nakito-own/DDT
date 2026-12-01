import 'package:ddt_frontend/blocs/notifications/notifications_bloc.dart';
import 'package:ddt_frontend/services/notification_sound.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('plays a sound for mail, tasks and calendar events', () async {
    final sound = _CountingSound();
    final bloc = NotificationsBloc(sound: sound);
    addTearDown(bloc.close);

    await _send(bloc, id: 'mail', category: 'new_mail', title: 'Письмо');
    await _send(bloc, id: 'task', category: 'task_assigned', title: 'Задача');
    await _send(
      bloc,
      id: 'cal',
      category: 'calendar_updated',
      title: 'Встреча',
    );

    expect(sound.plays, 3);
  });

  test('stays quiet for a silent mailbox sync', () async {
    final sound = _CountingSound();
    final bloc = NotificationsBloc(sound: sound);
    addTearDown(bloc.close);

    await _send(bloc, id: 'sync', category: 'mail_updated', title: 'Почта');
    await _send(
      bloc,
      id: 'quiet',
      category: 'calendar_updated',
      title: 'Без изменений',
      silent: true,
    );

    expect(sound.plays, 0);
  });
}

Future<void> _send(
  NotificationsBloc bloc, {
  required String id,
  required String category,
  required String title,
  bool silent = false,
}) {
  final done = bloc.stream.firstWhere((state) => state.lastIncoming?.id == id);
  bloc.add(
    NotificationsMessageReceived({
      'event': 'notification',
      'data': {
        'id': id,
        'category': category,
        'title': title,
        'body': '',
        'timestamp': '2026-12-01T12:00:00Z',
        'silent': silent,
      },
    }),
  );
  return done;
}

class _CountingSound implements NotificationSound {
  var plays = 0;

  @override
  void play() => plays++;
}
