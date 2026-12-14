import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:ddt_frontend/blocs/calendar/calendar_bloc.dart';
import 'package:ddt_frontend/models/calendar_event.dart';
import 'package:ddt_frontend/models/colleague_calendar.dart';
import 'package:ddt_frontend/services/ews_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  CalendarEvent eventOn(DateTime start) {
    return CalendarEvent(
      id: 'evt-${start.millisecondsSinceEpoch}',
      subject: 'Встреча',
      start: start,
      end: start.add(const Duration(hours: 1)),
      location: null,
      organizer: null,
    );
  }

  test('view mode switch does not show a refresh animation', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    api.nextEvents = [eventOn(DateTime(2026, 10, 6, 10))];
    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => !state.isLoading);

    api.nextEvents = [eventOn(DateTime(2026, 10, 6, 11))];
    bloc.add(const CalendarViewModeChanged(CalendarViewMode.day));

    final inFlight = await bloc.stream.firstWhere(
      (state) => state.viewMode == CalendarViewMode.day,
    );
    expect(inFlight.isRefreshing, isFalse);
    expect(inFlight.isLoading, isFalse);

    final settled = await bloc.stream.firstWhere(
      (state) =>
          state.viewMode == CalendarViewMode.day &&
          state.events.any((event) => event.subject == 'Встреча') &&
          !state.isLoading,
    );
    expect(settled.isRefreshing, isFalse);
    expect(settled.isLoading, isFalse);
  });

  test(
    'opening a loaded event focuses its day and asks for a tooltip',
    () async {
      final api = _FakeEwsApi();
      final bloc = CalendarBloc(api: api);
      addTearDown(bloc.close);

      final start = DateTime(2026, 12, 15, 15);
      final event = eventOn(start);
      api.nextEvents = [event];
      bloc.add(const CalendarEventsLoadRequested());
      await bloc.stream.firstWhere((state) => state.events.isNotEmpty);

      api.nextEvents = [eventOn(DateTime(2026, 1, 1, 9))];
      bloc.add(
        CalendarEventOpenRequested(
          eventId: event.id,
          subject: event.subject,
          start: start,
        ),
      );

      final opened = await bloc.stream.firstWhere(
        (state) => state.pendingOpen != null,
      );
      expect(opened.pendingOpen!.eventId, event.id);
      expect(opened.pendingOpen!.subject, event.subject);
      expect(opened.focusedDate, start);
      expect(opened.events.single.id, event.id);

      bloc.add(CalendarEventOpenConsumed(opened.pendingOpen!.token));
      final cleared = await bloc.stream.firstWhere(
        (state) => state.pendingOpen == null,
      );
      expect(cleared.focusedDate, start);
    },
  );

  test('forced refresh is the only path that sets isRefreshing', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    api.holdNextFetch = Completer<void>();
    api.nextEvents = [eventOn(DateTime(2026, 10, 6, 10))];
    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => state.isLoading);
    api.holdNextFetch!.complete();
    await bloc.stream.firstWhere((state) => !state.isLoading);

    api.holdNextFetch = Completer<void>();
    bloc.add(const CalendarEventsRefreshRequested(showAnimation: true));
    final refreshing = await bloc.stream.firstWhere(
      (state) => state.isRefreshing,
    );
    expect(refreshing.isRefreshing, isTrue);

    api.holdNextFetch!.complete();
    final done = await bloc.stream.firstWhere((state) => !state.isRefreshing);
    expect(done.isRefreshing, isFalse);
  });

  test(
    'scrolling to the same month does not emit a new focused date',
    () async {
      final api = _FakeEwsApi();
      final bloc = CalendarBloc(api: api);
      addTearDown(bloc.close);

      bloc.add(const CalendarViewModeChanged(CalendarViewMode.month));
      bloc.add(CalendarVisibleMonthChanged(DateTime(2026, 3, 1)));
      await bloc.stream.firstWhere(
        (state) =>
            state.viewMode == CalendarViewMode.month &&
            state.focusedDate?.year == 2026 &&
            state.focusedDate?.month == 3,
      );

      bloc.add(CalendarVisibleMonthChanged(DateTime(2026, 3, 18)));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.effectiveFocusedDate.month, 3);
      expect(bloc.state.effectiveFocusedDate.day, 1);
    },
  );

  test('enabled colleague calendar appears in visible events', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    api.nextEvents = [eventOn(DateTime(2026, 10, 6, 10))];
    api.colleagueEvents['ivanov@mos.ru'] = [
      CalendarEvent(
        id: 'col-1',
        subject: 'Планёрка',
        start: DateTime(2026, 10, 6, 12),
        end: DateTime(2026, 10, 6, 13),
        location: null,
        organizer: 'ivanov@mos.ru',
      ),
    ];

    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => !state.isLoading);

    bloc.add(
      const CalendarColleagueAdded(
        email: 'ivanov@mos.ru',
        displayName: 'Иванов',
      ),
    );
    final withColleague = await bloc.stream.firstWhere(
      (state) =>
          state.colleagues.any(
            (calendar) => calendar.email == 'ivanov@mos.ru',
          ) &&
          !state.colleagues.first.isLoading,
    );
    expect(
      withColleague.visibleEvents.any((event) => event.subject == 'Планёрка'),
      isTrue,
    );
    expect(
      withColleague.visibleEvents.any((event) => event.subject == 'Встреча'),
      isTrue,
    );

    bloc.add(
      const CalendarColleagueToggled(email: 'ivanov@mos.ru', enabled: false),
    );
    final hidden = await bloc.stream.firstWhere(
      (state) => state.colleagues.any((calendar) => !calendar.enabled),
    );
    expect(
      hidden.visibleEvents.any((event) => event.subject == 'Планёрка'),
      isFalse,
    );
    expect(
      hidden.visibleEvents.any((event) => event.subject == 'Встреча'),
      isTrue,
    );

    bloc.add(const CalendarOwnToggled(enabled: false));
    final ownHidden = await bloc.stream.firstWhere(
      (state) => !state.ownCalendarEnabled,
    );
    expect(ownHidden.visibleEvents, isEmpty);
  });

  test('colleague stays hidden when toggled off during loading', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    api.nextEvents = [eventOn(DateTime(2026, 10, 6, 10))];
    api.colleagueEvents['ivanov@mos.ru'] = [
      CalendarEvent(
        id: 'col-1',
        subject: 'Планёрка',
        start: DateTime(2026, 10, 6, 12),
        end: DateTime(2026, 10, 6, 13),
        location: null,
        organizer: 'ivanov@mos.ru',
      ),
    ];
    api.holdColleagueFetch = Completer<void>();

    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => !state.isLoading);

    bloc.add(
      const CalendarColleagueAdded(
        email: 'ivanov@mos.ru',
        displayName: 'Иванов',
      ),
    );
    await bloc.stream.firstWhere(
      (state) => state.colleagues.any((calendar) => calendar.isLoading),
    );

    bloc.add(
      const CalendarColleagueToggled(email: 'ivanov@mos.ru', enabled: false),
    );
    final hidden = await bloc.stream.firstWhere(
      (state) => state.colleagues.any((calendar) => !calendar.enabled),
    );
    expect(hidden.colleagues.single.isLoading, isFalse);
    expect(
      hidden.visibleEvents.any((event) => event.subject == 'Планёрка'),
      isFalse,
    );

    api.holdColleagueFetch!.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(bloc.state.colleagues.single.enabled, isFalse);
    expect(bloc.state.colleagues.single.isLoading, isFalse);
    expect(
      bloc.state.visibleEvents.any((event) => event.subject == 'Планёрка'),
      isFalse,
    );
  });

  test('editing an event replaces it instead of creating another', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    final original = eventOn(DateTime(2026, 10, 6, 10));
    final other = eventOn(DateTime(2026, 10, 6, 15));
    api.nextEvents = [original, other];
    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => state.events.length == 2);

    bloc.add(
      CalendarEventUpdateRequested(
        eventId: original.id,
        subject: 'Перенесено',
        start: DateTime(2026, 10, 7, 12),
        end: DateTime(2026, 10, 7, 13),
        location: 'Переговорка',
      ),
    );

    final saved = await bloc.stream.firstWhere(
      (state) =>
          !state.isCreating &&
          state.events.any((event) => event.subject == 'Перенесено'),
    );
    expect(saved.events, hasLength(2));
    expect(saved.events.map((event) => event.id), contains(original.id));
    expect(
      saved.events.map((event) => event.id),
      isNot(contains('${original.id}-copy')),
    );
    final updated = saved.events.singleWhere(
      (event) => event.id == original.id,
    );
    expect(updated.subject, 'Перенесено');
    expect(updated.location, 'Переговорка');
    expect(api.lastUpdatedId, original.id);
  });

  test('deleting an event removes only that event', () async {
    final api = _FakeEwsApi();
    final bloc = CalendarBloc(api: api);
    addTearDown(bloc.close);

    final original = eventOn(DateTime(2026, 10, 6, 10));
    final other = eventOn(DateTime(2026, 10, 6, 15));
    api.nextEvents = [original, other];
    bloc.add(const CalendarEventsLoadRequested());
    await bloc.stream.firstWhere((state) => state.events.length == 2);

    bloc.add(CalendarEventDeleteRequested(eventId: original.id));
    final saved = await bloc.stream.firstWhere(
      (state) => !state.isCreating && state.events.length == 1,
    );
    expect(saved.events.single.id, other.id);
    expect(api.lastDeletedId, original.id);
  });
}

class _FakeEwsApi extends EwsApi {
  _FakeEwsApi();

  List<CalendarEvent> nextEvents = const [];
  Completer<void>? holdNextFetch;
  Completer<void>? holdColleagueFetch;
  final Map<String, List<CalendarEvent>> colleagueEvents = {};
  String? lastUpdatedId;
  String? lastDeletedId;

  @override
  Future<void> deleteCalendarEvent(String eventId) async {
    lastDeletedId = eventId;
  }

  @override
  Future<CalendarEvent> updateCalendarEvent({
    required String eventId,
    required String subject,
    required DateTime start,
    required DateTime end,
    String? location,
    String? body,
    List<CalendarPerson> attendees = const [],
    List<CalendarPerson> optionalAttendees = const [],
    bool isMeeting = false,
    bool syncDetails = false,
  }) async {
    lastUpdatedId = eventId;
    return CalendarEvent(
      id: eventId,
      subject: subject,
      start: start,
      end: end,
      location: location,
      organizer: null,
    );
  }

  @override
  Future<List<CalendarEvent>> fetchCalendarEvents({
    DateTime? start,
    DateTime? end,
  }) async {
    final hold = holdNextFetch;
    if (hold != null) {
      await hold.future;
    }
    return List<CalendarEvent>.of(nextEvents);
  }

  @override
  Future<ColleagueCalendar> fetchColleagueCalendar({
    required String email,
    required int colorIndex,
    bool enabled = true,
    DateTime? start,
    DateTime? end,
  }) async {
    final hold = holdColleagueFetch;
    if (hold != null) await hold.future;
    final events = colleagueEvents[email.toLowerCase()] ?? const [];
    return ColleagueCalendar(
      email: email.toLowerCase(),
      displayName: email,
      colorIndex: colorIndex,
      enabled: enabled,
      events: [
        for (final event in events)
          event.copyWith(
            isColleague: true,
            colorIndex: colorIndex,
            mailbox: email.toLowerCase(),
          ),
      ],
    );
  }

  @override
  Future<List<ColleagueCalendar>> fetchColleagueCalendars({
    required List<ColleagueCalendar> calendars,
    DateTime? start,
    DateTime? end,
  }) async {
    return [
      for (final calendar in calendars)
        await fetchColleagueCalendar(
          email: calendar.email,
          colorIndex: calendar.colorIndex,
          enabled: calendar.enabled,
          start: start,
          end: end,
        ),
    ];
  }
}
