import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_storage/get_storage.dart';

import '../../models/calendar_event.dart';
import '../../models/colleague_calendar.dart';
import '../../services/ews_api.dart';
import '../../utils/calendar_open.dart';

part 'calendar_event.dart';
part 'calendar_state.dart';

class CalendarBloc extends Bloc<CalendarBlocEvent, CalendarState> {
  CalendarBloc({EwsApi? api, GetStorage? storage})
    : _api = api ?? ewsApi,
      _storage = storage,
      super(CalendarState(focusedDate: DateTime.now())) {
    on<CalendarSessionCleared>(_onSessionCleared);
    on<CalendarOwnerConfigured>(_onOwnerConfigured);
    on<CalendarEventsLoadRequested>(_onEventsLoadRequested);
    on<CalendarEventsRefreshRequested>(_onEventsRefreshRequested);
    on<CalendarViewModeChanged>(_onViewModeChanged);
    on<CalendarGoToTodayRequested>(_onGoToTodayRequested);
    on<CalendarGoPreviousRequested>(_onGoPreviousRequested);
    on<CalendarGoNextRequested>(_onGoNextRequested);
    on<CalendarEventOpenRequested>(_onEventOpenRequested);
    on<CalendarEventOpenConsumed>(_onEventOpenConsumed);
    on<CalendarVisibleMonthChanged>(_onVisibleMonthChanged);
    on<CalendarPlannerDayChanged>(_onPlannerDayChanged);
    on<CalendarEventCreateRequested>(_onEventCreateRequested);
    on<CalendarEventUpdateRequested>(_onEventUpdateRequested);
    on<CalendarEventDeleteRequested>(_onEventDeleteRequested);
    on<CalendarEventRespondRequested>(_onEventRespondRequested);
    on<CalendarOwnToggled>(_onOwnToggled);
    on<CalendarColleagueToggled>(_onColleagueToggled);
    on<CalendarColleagueAdded>(_onColleagueAdded);
    on<CalendarColleagueRemoved>(_onColleagueRemoved);
    on<_ColleagueCalendarsRefreshRequested>(_onColleagueCalendarsRefresh);
    on<_ColleagueCalendarLoadRequested>(_onColleagueCalendarLoad);
    on<CalendarPeopleSearchRequested>(_onPeopleSearchRequested);
  }

  final EwsApi _api;
  final GetStorage? _storage;

  /// Пользователь уже выбирал формат. Пока ложь, мобильная вёрстка
  /// один раз ставит «День».
  bool viewModeChosen = false;

  DateTime? _loadedStart;
  DateTime? _loadedEnd;
  int _requestGeneration = 0;
  int _sessionGeneration = 0;
  bool _backgroundRefreshInFlight = false;
  bool _backgroundRefreshQueued = false;
  int _colleagueBatchGeneration = 0;
  final Map<String, int> _colleagueLoadGeneration = {};
  int _openRequestToken = 0;

  // ─── Load / Refresh ───────────────────────────────────────────────────────

  void _onSessionCleared(
    CalendarSessionCleared event,
    Emitter<CalendarState> emit,
  ) {
    _requestGeneration++;
    _sessionGeneration++;
    _backgroundRefreshQueued = false;
    _colleagueBatchGeneration++;
    _colleagueLoadGeneration.clear();
    _loadedStart = null;
    _loadedEnd = null;
    emit(CalendarState(focusedDate: DateTime.now()));
  }

  void _onOwnerConfigured(
    CalendarOwnerConfigured event,
    Emitter<CalendarState> emit,
  ) {
    final email = event.email.trim().toLowerCase();
    if (email.isEmpty) return;
    if (state.ownerEmail == email &&
        state.ownerDisplayName == event.displayName) {
      return;
    }
    final saved = _readSavedSources(email);
    emit(
      state.copyWith(
        ownerEmail: () => email,
        ownerDisplayName: () => event.displayName,
        ownCalendarEnabled: saved.ownEnabled,
        colleagues: saved.colleagues,
        peopleQuery: '',
        peopleResults: const [],
      ),
    );
  }

  Future<void> _onEventsLoadRequested(
    CalendarEventsLoadRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (state.events.isEmpty) {
      emit(state.copyWith(isLoading: true, errorMessage: () => null));
    }
    await _fetchEvents(emit);
  }

  Future<void> _onEventsRefreshRequested(
    CalendarEventsRefreshRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (event.showAnimation) {
      emit(state.copyWith(isRefreshing: true, errorMessage: () => null));
      await _fetchEvents(emit);
      return;
    }
    if (_backgroundRefreshInFlight) {
      _backgroundRefreshQueued = true;
      return;
    }
    _backgroundRefreshInFlight = true;
    final sessionGeneration = _sessionGeneration;
    try {
      await _fetchEvents(emit);
    } finally {
      _backgroundRefreshInFlight = false;
    }
    if (_backgroundRefreshQueued && sessionGeneration == _sessionGeneration) {
      _backgroundRefreshQueued = false;
      add(const CalendarEventsRefreshRequested());
    }
  }

  Future<void> _fetchEvents(Emitter<CalendarState> emit) async {
    final generation = ++_requestGeneration;
    try {
      final range = _fetchRangeFor(state.effectiveFocusedDate, state.viewMode);
      final result = await _api.fetchCalendarEvents(
        start: range.start,
        end: range.end,
      );
      if (generation != _requestGeneration) return;
      final sorted = List<CalendarEvent>.of(result)
        ..sort((a, b) {
          final aStart = a.start ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bStart = b.start ?? DateTime.fromMillisecondsSinceEpoch(0);
          return aStart.compareTo(bStart);
        });
      _loadedStart = range.start;
      _loadedEnd = range.end;
      emit(
        state.copyWith(
          isLoading: false,
          isRefreshing: false,
          events: sorted,
          errorMessage: () => null,
        ),
      );
      if (generation != _requestGeneration) return;
      _scheduleColleagueRefresh(emit, range);
    } catch (error) {
      if (generation != _requestGeneration) return;
      emit(
        state.copyWith(
          isLoading: false,
          isRefreshing: false,
          errorMessage: () => error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  void _scheduleColleagueRefresh(
    Emitter<CalendarState> emit,
    ({DateTime start, DateTime end}) range,
  ) {
    final generation = ++_colleagueBatchGeneration;
    final emails = [
      for (final calendar in state.colleagues)
        if (calendar.enabled) calendar.email,
    ];
    final pending = [
      for (final calendar in state.colleagues)
        if (calendar.enabled)
          calendar.copyWith(isLoading: true, error: () => null)
        else
          calendar.copyWith(isLoading: false),
    ];
    final loadingChanged = !_sameColleagueLoading(state.colleagues, pending);
    if (loadingChanged) {
      emit(state.copyWith(colleagues: pending));
    }
    if (emails.isEmpty) return;
    add(
      _ColleagueCalendarsRefreshRequested(
        generation: generation,
        requestGeneration: _requestGeneration,
        emails: emails,
        start: range.start,
        end: range.end,
      ),
    );
  }

  bool _sameColleagueLoading(
    List<ColleagueCalendar> previous,
    List<ColleagueCalendar> next,
  ) {
    if (previous.length != next.length) return false;
    for (var i = 0; i < previous.length; i++) {
      if (previous[i].email != next[i].email ||
          previous[i].isLoading != next[i].isLoading ||
          previous[i].enabled != next[i].enabled) {
        return false;
      }
    }
    return true;
  }

  Future<void> _onColleagueCalendarsRefresh(
    _ColleagueCalendarsRefreshRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (event.generation != _colleagueBatchGeneration) return;
    if (event.requestGeneration != _requestGeneration) return;
    final sessionGeneration = _sessionGeneration;
    final targets = [
      for (final calendar in state.colleagues)
        if (event.emails.contains(calendar.email) && calendar.enabled) calendar,
    ];
    if (targets.isEmpty) return;

    try {
      final fetched = await _api.fetchColleagueCalendars(
        calendars: targets,
        start: event.start,
        end: event.end,
      );
      if (sessionGeneration != _sessionGeneration) return;
      if (event.generation != _colleagueBatchGeneration) return;
      if (event.requestGeneration != _requestGeneration) return;
      emit(
        state.copyWith(
          colleagues: _mergeColleagueCalendars(state.colleagues, fetched),
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      if (event.generation != _colleagueBatchGeneration) return;
      if (event.requestGeneration != _requestGeneration) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      final failed = event.emails.toSet();
      emit(
        state.copyWith(
          colleagues: [
            for (final calendar in state.colleagues)
              if (failed.contains(calendar.email) && calendar.enabled)
                calendar.copyWith(isLoading: false, error: () => message)
              else
                calendar,
          ],
        ),
      );
    }
  }

  Future<void> _onColleagueCalendarLoad(
    _ColleagueCalendarLoadRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (_colleagueLoadGeneration[event.email] != event.generation) return;
    final sessionGeneration = _sessionGeneration;
    final requestGeneration = _requestGeneration;
    final current = _colleagueByEmail(state.colleagues, event.email);
    if (current == null || !current.enabled) return;

    final range = _fetchRangeFor(state.effectiveFocusedDate, state.viewMode);
    try {
      final fetched = await _api.fetchColleagueCalendar(
        email: current.email,
        colorIndex: current.colorIndex,
        enabled: true,
        start: range.start,
        end: range.end,
      );
      if (sessionGeneration != _sessionGeneration) return;
      if (requestGeneration != _requestGeneration) return;
      if (_colleagueLoadGeneration[event.email] != event.generation) return;
      final latest = _colleagueByEmail(state.colleagues, event.email);
      if (latest == null || !latest.enabled) return;
      emit(
        state.copyWith(
          colleagues: [
            for (final calendar in state.colleagues)
              if (calendar.email == event.email)
                fetched.copyWith(
                  displayName: latest.displayName,
                  colorIndex: latest.colorIndex,
                  enabled: true,
                  isLoading: false,
                )
              else
                calendar,
          ],
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      if (requestGeneration != _requestGeneration) return;
      if (_colleagueLoadGeneration[event.email] != event.generation) return;
      final latest = _colleagueByEmail(state.colleagues, event.email);
      if (latest == null || !latest.enabled) return;
      emit(
        state.copyWith(
          colleagues: [
            for (final calendar in state.colleagues)
              if (calendar.email == event.email)
                calendar.copyWith(
                  isLoading: false,
                  error: () => error.toString().replaceFirst('Exception: ', ''),
                )
              else
                calendar,
          ],
        ),
      );
    }
  }

  ColleagueCalendar? _colleagueByEmail(
    List<ColleagueCalendar> calendars,
    String email,
  ) {
    for (final calendar in calendars) {
      if (calendar.email == email) return calendar;
    }
    return null;
  }

  List<ColleagueCalendar> _mergeColleagueCalendars(
    List<ColleagueCalendar> current,
    List<ColleagueCalendar> fetched,
  ) {
    final byEmail = {
      for (final calendar in fetched) calendar.email.toLowerCase(): calendar,
    };
    return [
      for (final calendar in current)
        if (calendar.enabled && byEmail.containsKey(calendar.email))
          byEmail[calendar.email]!.copyWith(
            displayName: calendar.displayName,
            colorIndex: calendar.colorIndex,
            enabled: true,
            isLoading: false,
          )
        else
          calendar,
    ];
  }

  void _requestColleagueLoad(String email) {
    final generation = (_colleagueLoadGeneration[email] ?? 0) + 1;
    _colleagueLoadGeneration[email] = generation;
    add(_ColleagueCalendarLoadRequested(email, generation));
  }

  void _invalidateColleagueLoad(String email) {
    _colleagueLoadGeneration[email] =
        (_colleagueLoadGeneration[email] ?? 0) + 1;
  }

  // ─── Navigation ───────────────────────────────────────────────────────────

  void _onViewModeChanged(
    CalendarViewModeChanged event,
    Emitter<CalendarState> emit,
  ) {
    viewModeChosen = true;
    if (state.viewMode == event.mode) return;
    emit(state.copyWith(viewMode: event.mode));
    add(const CalendarEventsLoadRequested());
  }

  void _onGoToTodayRequested(
    CalendarGoToTodayRequested event,
    Emitter<CalendarState> emit,
  ) {
    emit(state.copyWith(focusedDate: () => DateTime.now()));
    add(const CalendarEventsLoadRequested());
  }

  void _onGoPreviousRequested(
    CalendarGoPreviousRequested event,
    Emitter<CalendarState> emit,
  ) {
    final current = state.effectiveFocusedDate;
    final next = switch (state.viewMode) {
      CalendarViewMode.day => DateTime(
        current.year,
        current.month,
        current.day - 1,
      ),
      CalendarViewMode.week => DateTime(
        current.year,
        current.month,
        current.day - 7,
      ),
      CalendarViewMode.month => DateTime(current.year, current.month - 1, 1),
    };
    emit(state.copyWith(focusedDate: () => next));
    add(const CalendarEventsLoadRequested());
  }

  void _onGoNextRequested(
    CalendarGoNextRequested event,
    Emitter<CalendarState> emit,
  ) {
    final current = state.effectiveFocusedDate;
    final next = switch (state.viewMode) {
      CalendarViewMode.day => DateTime(
        current.year,
        current.month,
        current.day + 1,
      ),
      CalendarViewMode.week => DateTime(
        current.year,
        current.month,
        current.day + 7,
      ),
      CalendarViewMode.month => DateTime(current.year, current.month + 1, 1),
    };
    emit(state.copyWith(focusedDate: () => next));
    add(const CalendarEventsLoadRequested());
  }

  Future<void> _onEventOpenRequested(
    CalendarEventOpenRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final sessionGeneration = _sessionGeneration;
    final focus = event.start ?? state.effectiveFocusedDate;
    final known = findCalendarEventForOpen(
      state.visibleEvents,
      eventId: event.eventId,
      subject: event.subject,
      start: event.start,
    );
    if (known == null) {
      emit(state.copyWith(focusedDate: () => focus, errorMessage: () => null));
      await _fetchEvents(emit);
      if (emit.isDone || sessionGeneration != _sessionGeneration) return;
    }
    emit(
      state.copyWith(
        focusedDate: () => focus,
        pendingOpen: () => CalendarFocusRequest(
          token: ++_openRequestToken,
          eventId: event.eventId,
          subject: event.subject,
          start: event.start,
        ),
      ),
    );
  }

  void _onEventOpenConsumed(
    CalendarEventOpenConsumed event,
    Emitter<CalendarState> emit,
  ) {
    final pending = state.pendingOpen;
    if (pending == null || pending.token != event.token) return;
    emit(state.copyWith(pendingOpen: () => null));
  }

  void _onVisibleMonthChanged(
    CalendarVisibleMonthChanged event,
    Emitter<CalendarState> emit,
  ) {
    final next = DateTime(event.date.year, event.date.month);
    final current = state.effectiveFocusedDate;
    if (current.year == next.year && current.month == next.month) {
      return;
    }
    emit(state.copyWith(focusedDate: () => next));
    _loadEventsIfNeeded(emit, next);
  }

  void _onPlannerDayChanged(
    CalendarPlannerDayChanged event,
    Emitter<CalendarState> emit,
  ) {
    final next = DateTime(event.date.year, event.date.month, event.date.day);
    final current = state.effectiveFocusedDate;
    if (current.year == next.year &&
        current.month == next.month &&
        current.day == next.day) {
      return;
    }
    emit(state.copyWith(focusedDate: () => next));
    _loadEventsIfNeeded(emit, next);
  }

  void _loadEventsIfNeeded(Emitter<CalendarState> emit, DateTime day) {
    if (_loadedStart == null || _loadedEnd == null) {
      add(const CalendarEventsLoadRequested());
      return;
    }
    const buffer = Duration(days: 5);
    if (day.isBefore(_loadedStart!.add(buffer)) ||
        day.isAfter(_loadedEnd!.subtract(buffer))) {
      add(const CalendarEventsLoadRequested());
    }
  }

  // ─── CRUD ─────────────────────────────────────────────────────────────────

  Future<void> _onEventCreateRequested(
    CalendarEventCreateRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final sessionGeneration = _sessionGeneration;
    emit(state.copyWith(isCreating: true, errorMessage: () => null));
    try {
      final created = await _api.createCalendarEvent(
        subject: event.subject,
        start: event.start,
        end: event.end,
        location: event.location,
        body: event.body,
        attendees: event.attendees,
      );
      if (sessionGeneration != _sessionGeneration) return;
      final sorted = [...state.events, created]
        ..sort((a, b) {
          final aStart = a.start ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bStart = b.start ?? DateTime.fromMillisecondsSinceEpoch(0);
          return aStart.compareTo(bStart);
        });
      emit(
        state.copyWith(
          isCreating: false,
          events: sorted,
          errorMessage: () => null,
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      emit(
        state.copyWith(
          isCreating: false,
          errorMessage: () => error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  Future<void> _onEventUpdateRequested(
    CalendarEventUpdateRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final sessionGeneration = _sessionGeneration;
    emit(state.copyWith(isCreating: true, errorMessage: () => null));
    try {
      final updated = await _api.updateCalendarEvent(
        eventId: event.eventId,
        subject: event.subject,
        start: event.start,
        end: event.end,
        location: event.location,
        body: event.body,
        attendees: event.attendees,
        optionalAttendees: event.optionalAttendees,
        isMeeting: event.isMeeting,
        syncDetails: event.syncDetails,
      );
      if (sessionGeneration != _sessionGeneration) return;
      final events = <CalendarEvent>[];
      var replaced = false;
      for (final item in state.events) {
        final same =
            item.id == event.eventId ||
            (updated.id.isNotEmpty && item.id == updated.id);
        if (!same) {
          events.add(item);
          continue;
        }
        if (!replaced) {
          events.add(_applyEventUpdate(item, updated, event));
          replaced = true;
        }
      }
      if (!replaced) {
        events.add(
          updated.copyWith(
            subject: event.subject,
            start: event.start,
            end: event.end,
            location: event.location?.trim() ?? '',
          ),
        );
      }
      events.sort((a, b) {
        final aStart = a.start ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bStart = b.start ?? DateTime.fromMillisecondsSinceEpoch(0);
        return aStart.compareTo(bStart);
      });
      emit(
        state.copyWith(
          isCreating: false,
          events: events,
          errorMessage: () => null,
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      emit(
        state.copyWith(
          isCreating: false,
          errorMessage: () => error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  Future<void> _onEventDeleteRequested(
    CalendarEventDeleteRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final sessionGeneration = _sessionGeneration;
    emit(state.copyWith(isCreating: true, errorMessage: () => null));
    try {
      await _api.deleteCalendarEvent(event.eventId);
      if (sessionGeneration != _sessionGeneration) return;
      emit(
        state.copyWith(
          isCreating: false,
          events: [
            for (final item in state.events)
              if (item.id != event.eventId) item,
          ],
          errorMessage: () => null,
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      emit(
        state.copyWith(
          isCreating: false,
          errorMessage: () => error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  CalendarEvent _applyEventUpdate(
    CalendarEvent previous,
    CalendarEvent updated,
    CalendarEventUpdateRequested request,
  ) {
    final location = request.location?.trim() ?? '';
    final saved = updated.copyWith(
      id: updated.id.isEmpty ? previous.id : updated.id,
      subject: request.subject,
      start: request.start,
      end: request.end,
      location: location,
      colorIndex: updated.colorIndex ?? previous.colorIndex,
      mailbox: updated.mailbox ?? previous.mailbox,
      ownerName: updated.ownerName ?? previous.ownerName,
      isColleague: previous.isColleague,
      isRecurring: previous.isRecurring || updated.isRecurring,
      myResponseType: updated.myResponseType ?? previous.myResponseType,
      organizer: updated.organizer ?? previous.organizer,
      organizerEmail: updated.organizerEmail ?? previous.organizerEmail,
      isMeeting: updated.isMeeting || previous.isMeeting || request.isMeeting,
      body: updated.body ?? previous.body,
      attendees: updated.attendees.isEmpty
          ? previous.attendees
          : updated.attendees,
    );
    if (!request.syncDetails) return saved;
    final formAttendees = [
      for (final person in request.attendees)
        CalendarAttendee(
          name: person.displayName.trim().isEmpty
              ? person.email
              : person.displayName.trim(),
          email: person.email,
          responseType: _responseTypeFor(person.email, updated.attendees),
        ),
      for (final person in request.optionalAttendees)
        CalendarAttendee(
          name: person.displayName.trim().isEmpty
              ? person.email
              : person.displayName.trim(),
          email: person.email,
          optional: true,
          responseType: _responseTypeFor(person.email, updated.attendees),
        ),
    ];
    return saved.copyWith(
      body: request.body?.trim() ?? '',
      bodyType: updated.body == null ? 'text' : updated.bodyType,
      attendees: formAttendees,
      detailLoaded: true,
      isMeeting: request.isMeeting || formAttendees.isNotEmpty,
    );
  }

  String? _responseTypeFor(String email, List<CalendarAttendee> attendees) {
    final needle = email.trim().toLowerCase();
    for (final attendee in attendees) {
      if ((attendee.email ?? '').trim().toLowerCase() == needle) {
        return attendee.responseType;
      }
    }
    return null;
  }

  Future<void> _onEventRespondRequested(
    CalendarEventRespondRequested event,
    Emitter<CalendarState> emit,
  ) async {
    if (event.event.isColleague) return;
    final sessionGeneration = _sessionGeneration;
    emit(state.copyWith(isResponding: true, errorMessage: () => null));
    try {
      final updated = await _api.respondToCalendarEvent(
        event.event.id,
        event.action,
      );
      if (sessionGeneration != _sessionGeneration) return;
      final events = state.events.map((e) {
        return e.id == updated.id ? updated : e;
      }).toList();
      emit(
        state.copyWith(
          isResponding: false,
          events: events,
          errorMessage: () => null,
        ),
      );
    } catch (error) {
      if (sessionGeneration != _sessionGeneration) return;
      emit(
        state.copyWith(
          isResponding: false,
          errorMessage: () => error.toString().replaceFirst('Exception: ', ''),
        ),
      );
    }
  }

  void _onOwnToggled(CalendarOwnToggled event, Emitter<CalendarState> emit) {
    if (state.ownCalendarEnabled == event.enabled) return;
    emit(state.copyWith(ownCalendarEnabled: event.enabled));
    _persistSources();
  }

  void _onColleagueToggled(
    CalendarColleagueToggled event,
    Emitter<CalendarState> emit,
  ) {
    final email = event.email.trim().toLowerCase();
    final index = state.colleagues.indexWhere(
      (calendar) => calendar.email == email,
    );
    if (index < 0) return;
    final current = state.colleagues[index];
    if (current.enabled == event.enabled) return;

    final updated = [...state.colleagues];
    if (!event.enabled) {
      _invalidateColleagueLoad(email);
      updated[index] = current.copyWith(
        enabled: false,
        isLoading: false,
        events: const [],
      );
      emit(state.copyWith(colleagues: updated));
      _persistSources();
      return;
    }

    updated[index] = current.copyWith(
      enabled: true,
      isLoading: true,
      error: () => null,
    );
    emit(state.copyWith(colleagues: updated));
    _persistSources();
    _requestColleagueLoad(email);
  }

  void _onColleagueAdded(
    CalendarColleagueAdded event,
    Emitter<CalendarState> emit,
  ) {
    final email = event.email.trim().toLowerCase();
    if (email.isEmpty) return;
    if (state.ownerEmail != null && email == state.ownerEmail) return;

    final existingIndex = state.colleagues.indexWhere(
      (calendar) => calendar.email == email,
    );
    if (existingIndex >= 0) {
      emit(state.copyWith(peopleQuery: '', peopleResults: const []));
      add(CalendarColleagueToggled(email: email, enabled: true));
      return;
    }

    final added = ColleagueCalendar(
      email: email,
      displayName: event.displayName.trim().isEmpty
          ? email
          : event.displayName.trim(),
      colorIndex: _nextColorIndex(state.colleagues),
      enabled: true,
      isLoading: true,
    );
    emit(
      state.copyWith(
        colleagues: [...state.colleagues, added],
        peopleQuery: '',
        peopleResults: const [],
      ),
    );
    _persistSources();
    _requestColleagueLoad(email);
  }

  void _onColleagueRemoved(
    CalendarColleagueRemoved event,
    Emitter<CalendarState> emit,
  ) {
    final email = event.email.trim().toLowerCase();
    final next = [
      for (final calendar in state.colleagues)
        if (calendar.email != email) calendar,
    ];
    if (next.length == state.colleagues.length) return;
    emit(state.copyWith(colleagues: next));
    _persistSources();
  }

  Future<void> _onPeopleSearchRequested(
    CalendarPeopleSearchRequested event,
    Emitter<CalendarState> emit,
  ) async {
    final query = event.query.trim();
    emit(
      state.copyWith(
        peopleQuery: query,
        isSearchingPeople: query.isNotEmpty,
        peopleResults: query.isEmpty ? const [] : state.peopleResults,
      ),
    );
    if (query.isEmpty) return;
    final sessionGeneration = _sessionGeneration;
    try {
      final results = await _api.searchCalendarPeople(query);
      if (sessionGeneration != _sessionGeneration) return;
      if (state.peopleQuery != query) return;
      final known = {
        if (state.ownerEmail != null) state.ownerEmail!,
        for (final calendar in state.colleagues) calendar.email,
      };
      emit(
        state.copyWith(
          isSearchingPeople: false,
          peopleResults: [
            for (final person in results)
              if (!known.contains(person.email.toLowerCase())) person,
          ],
        ),
      );
    } catch (_) {
      if (sessionGeneration != _sessionGeneration) return;
      if (state.peopleQuery != query) return;
      emit(state.copyWith(isSearchingPeople: false, peopleResults: const []));
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  ({DateTime start, DateTime end}) _fetchRangeFor(
    DateTime anchor,
    CalendarViewMode mode,
  ) {
    return switch (mode) {
      CalendarViewMode.day => (
        start: DateTime(
          anchor.year,
          anchor.month,
          anchor.day,
        ).subtract(const Duration(days: 14)),
        end: DateTime(
          anchor.year,
          anchor.month,
          anchor.day,
        ).add(const Duration(days: 15)),
      ),
      CalendarViewMode.week => (
        start: CalendarState.startOfWeek(
          anchor,
        ).subtract(const Duration(days: 21)),
        end: CalendarState.startOfWeek(anchor).add(const Duration(days: 28)),
      ),
      CalendarViewMode.month => _monthFetchRange(anchor),
    };
  }

  ({DateTime start, DateTime end}) _monthFetchRange(DateTime anchor) {
    final monthStart = DateTime(anchor.year, anchor.month, 1);
    final monthEnd = DateTime(anchor.year, anchor.month + 1, 0);
    final weekStart = CalendarState.startOfWeek(monthStart);
    final weekEnd = CalendarState.startOfWeek(monthEnd);
    return (
      start: weekStart.subtract(const Duration(days: 7)),
      end: weekEnd.add(const Duration(days: 14)),
    );
  }

  int _nextColorIndex(List<ColleagueCalendar> colleagues) {
    final maxIndex = CalendarPalette.colors.length;
    final used = {for (final calendar in colleagues) calendar.colorIndex};
    for (var index = 1; index < maxIndex; index++) {
      if (!used.contains(index)) return index;
    }
    return (colleagues.length % (maxIndex - 1)) + 1;
  }

  String? _storageKey() {
    final email = state.ownerEmail;
    if (email == null || email.isEmpty) return null;
    return 'calendar_sources_$email';
  }

  ({bool ownEnabled, List<ColleagueCalendar> colleagues}) _readSavedSources(
    String email,
  ) {
    final storage = _storage;
    if (storage == null) {
      return (ownEnabled: true, colleagues: const []);
    }
    try {
      final raw = storage.read('calendar_sources_$email');
      if (raw is! Map) {
        return (ownEnabled: true, colleagues: const []);
      }
      final data = Map<String, dynamic>.from(raw);
      final colleagues = <ColleagueCalendar>[];
      for (final item in data['colleagues'] as List<dynamic>? ?? const []) {
        if (item is! Map) continue;
        colleagues.add(
          ColleagueCalendar.fromStorage(Map<String, dynamic>.from(item)),
        );
      }
      return (
        ownEnabled: data['ownEnabled'] as bool? ?? true,
        colleagues: colleagues,
      );
    } catch (_) {
      return (ownEnabled: true, colleagues: const []);
    }
  }

  void _persistSources() {
    final storage = _storage;
    final key = _storageKey();
    if (storage == null || key == null) return;
    try {
      storage.write(key, {
        'ownEnabled': state.ownCalendarEnabled,
        'colleagues': [
          for (final calendar in state.colleagues) calendar.toStorage(),
        ],
      });
    } catch (_) {}
  }
}
