import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:ddt_frontend/blocs/notifications/notifications_bloc.dart';
import 'package:ddt_frontend/theme/ddt_scale.dart';
import 'package:ddt_frontend/theme/ddt_theme.dart';
import 'package:ddt_frontend/widgets/calendar_event_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';

void main() {
  tearDown(() {
    for (final manager in toastification.managers.values) {
      manager.notifications.clear();
      manager.overlayEntry = null;
    }
  });

  setUpAll(() {
    AppColors.initialize(
      primary: const Color(0xFF5279C7),
      accent: const Color(0xFF8AA8E6),
    );
    AppTheme.initialize(
      primary: const Color(0xFF5279C7),
      accent: const Color(0xFF8AA8E6),
    );
  });

  testWidgets('calendar notice stays until it is closed and shows the agenda', (
    tester,
  ) async {
    final bloc = NotificationsBloc();
    addTearDown(bloc.close);

    await tester.pumpWidget(_host(bloc));
    bloc.add(
      NotificationsMessageReceived({
        'event': 'notification',
        'data': {
          'id': 'cal-1',
          'category': 'calendar_reminder',
          'title': 'Событие «Планёрка» назначено на 15:00',
          'body': 'Переговорка',
          'timestamp': '2026-12-01T12:00:00Z',
          'silent': false,
          'calendar_event': {
            'subject': 'Планёрка',
            'agenda': 'Обсудить релиз и сроки',
            'agenda_type': 'text',
            'location': 'Переговорка https://example.com/room',
            'start': '2026-12-01T12:00:00Z',
            'end': '2026-12-01T12:30:00Z',
          },
        },
      }),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Планёрка'), findsOneWidget);
    expect(find.text('Повестка'), findsOneWidget);
    expect(find.text('Обсудить релиз и сроки'), findsOneWidget);
    expect(find.text('Подключиться'), findsOneWidget);
    expect(bloc.state.items, hasLength(1));

    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Планёрка'), findsOneWidget);

    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Планёрка'), findsNothing);
  });

  testWidgets('mail stays out of the calendar notice stack', (tester) async {
    final bloc = NotificationsBloc();
    addTearDown(bloc.close);

    await tester.pumpWidget(_host(bloc));
    bloc.add(
      NotificationsMessageReceived({
        'event': 'notification',
        'data': {
          'id': 'mail-1',
          'category': 'new_mail',
          'title': 'Новое письмо',
          'body': 'От коллеги',
          'timestamp': '2026-12-01T12:00:00Z',
        },
      }),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Новое письмо'), findsNothing);
    expect(bloc.state.items, hasLength(1));
  });
}

Widget _host(NotificationsBloc bloc) {
  return MediaQuery(
    data: const MediaQueryData(size: Size(1440, 900)),
    child: DdtScaleScope(
      builder: (_, _) => MaterialApp(
        theme: DdtTheme.light(),
        home: BlocProvider.value(
          value: bloc,
          child: const Scaffold(body: CalendarEventNoticeStack()),
        ),
      ),
    ),
  );
}
