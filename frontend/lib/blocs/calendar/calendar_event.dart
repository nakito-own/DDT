part of 'calendar_bloc.dart';

sealed class CalendarBlocEvent extends Equatable {
  const CalendarBlocEvent();

  @override
  List<Object?> get props => [];
}

/// Очистить персональные данные календаря при завершении сессии.
final class CalendarSessionCleared extends CalendarBlocEvent {
  const CalendarSessionCleared();
}

/// Загрузить события при открытии раздела.
final class CalendarEventsLoadRequested extends CalendarBlocEvent {
  const CalendarEventsLoadRequested();
}

/// Обновить события (кнопка в аппбаре или WS-уведомление).
final class CalendarEventsRefreshRequested extends CalendarBlocEvent {
  const CalendarEventsRefreshRequested({this.showAnimation = false});

  /// Анимация только для явного действия пользователя.
  final bool showAnimation;

  @override
  List<Object?> get props => [showAnimation];
}

/// Пользователь переключил режим отображения (день/неделя/месяц).
final class CalendarViewModeChanged extends CalendarBlocEvent {
  const CalendarViewModeChanged(this.mode);

  final CalendarViewMode mode;

  @override
  List<Object?> get props => [mode];
}

/// Переместить фокус на сегодня.
final class CalendarGoToTodayRequested extends CalendarBlocEvent {
  const CalendarGoToTodayRequested();
}

/// Перейти к предыдущему периоду.
final class CalendarGoPreviousRequested extends CalendarBlocEvent {
  const CalendarGoPreviousRequested();
}

/// Перейти к следующему периоду.
final class CalendarGoNextRequested extends CalendarBlocEvent {
  const CalendarGoNextRequested();
}

/// Сфокусировать календарь на событии (например из уведомления).
final class CalendarEventOpenRequested extends CalendarBlocEvent {
  const CalendarEventOpenRequested({this.eventId, this.subject, this.start});

  final String? eventId;
  final String? subject;
  final DateTime? start;

  @override
  List<Object?> get props => [eventId, subject, start];
}

/// Страница календаря показала тултип и запрос больше не нужен.
final class CalendarEventOpenConsumed extends CalendarBlocEvent {
  const CalendarEventOpenConsumed(this.token);

  final int token;

  @override
  List<Object?> get props => [token];
}

/// Видимый месяц изменился (calendar widget callback).
final class CalendarVisibleMonthChanged extends CalendarBlocEvent {
  const CalendarVisibleMonthChanged(this.date);

  final DateTime date;

  @override
  List<Object?> get props => [date];
}

/// Видимый день в планнере изменился (calendar widget callback).
final class CalendarPlannerDayChanged extends CalendarBlocEvent {
  const CalendarPlannerDayChanged(this.date);

  final DateTime date;

  @override
  List<Object?> get props => [date];
}

/// Создать новое событие.
final class CalendarEventCreateRequested extends CalendarBlocEvent {
  const CalendarEventCreateRequested({
    required this.subject,
    required this.start,
    required this.end,
    this.location,
    this.body,
    this.attendees = const [],
  });

  final String subject;
  final DateTime start;
  final DateTime end;
  final String? location;
  final String? body;
  final List<CalendarPerson> attendees;

  @override
  List<Object?> get props => [subject, start, end, location, body, attendees];
}

/// Изменить существующее событие.
final class CalendarEventUpdateRequested extends CalendarBlocEvent {
  const CalendarEventUpdateRequested({
    required this.eventId,
    required this.subject,
    required this.start,
    required this.end,
    this.location,
    this.body,
    this.attendees = const [],
    this.optionalAttendees = const [],
    this.isMeeting = false,
    this.syncDetails = false,
  });

  final String eventId;
  final String subject;
  final DateTime start;
  final DateTime end;
  final String? location;
  final String? body;
  final List<CalendarPerson> attendees;
  final List<CalendarPerson> optionalAttendees;
  final bool isMeeting;

  /// Перезаписать описание и список участников.
  /// Пока карточка без детальной загрузки, эти поля не трогаем.
  final bool syncDetails;

  @override
  List<Object?> get props => [
    eventId,
    subject,
    start,
    end,
    location,
    body,
    attendees,
    optionalAttendees,
    isMeeting,
    syncDetails,
  ];
}

/// Удалить событие, если текущий пользователь его организатор.
final class CalendarEventDeleteRequested extends CalendarBlocEvent {
  const CalendarEventDeleteRequested({required this.eventId});

  final String eventId;

  @override
  List<Object?> get props => [eventId];
}

/// Ответить на приглашение.
final class CalendarEventRespondRequested extends CalendarBlocEvent {
  const CalendarEventRespondRequested({
    required this.event,
    required this.action,
  });

  final CalendarEvent event;
  final CalendarEventResponseAction action;

  @override
  List<Object?> get props => [event, action];
}

/// Владелец сессии известен — восстановить сохранённые календари коллег.
final class CalendarOwnerConfigured extends CalendarBlocEvent {
  const CalendarOwnerConfigured({
    required this.email,
    required this.displayName,
  });

  final String email;
  final String displayName;

  @override
  List<Object?> get props => [email, displayName];
}

/// Включить/выключить свой календарь.
final class CalendarOwnToggled extends CalendarBlocEvent {
  const CalendarOwnToggled({required this.enabled});

  final bool enabled;

  @override
  List<Object?> get props => [enabled];
}

/// Включить/выключить календарь коллеги.
final class CalendarColleagueToggled extends CalendarBlocEvent {
  const CalendarColleagueToggled({required this.email, required this.enabled});

  final String email;
  final bool enabled;

  @override
  List<Object?> get props => [email, enabled];
}

/// Добавить календарь коллеги в список просмотра.
final class CalendarColleagueAdded extends CalendarBlocEvent {
  const CalendarColleagueAdded({
    required this.email,
    required this.displayName,
  });

  final String email;
  final String displayName;

  @override
  List<Object?> get props => [email, displayName];
}

/// Убрать календарь коллеги из списка.
final class CalendarColleagueRemoved extends CalendarBlocEvent {
  const CalendarColleagueRemoved(this.email);

  final String email;

  @override
  List<Object?> get props => [email];
}

/// Фоновая подгрузка уже включённых календарей коллег.
final class _ColleagueCalendarsRefreshRequested extends CalendarBlocEvent {
  const _ColleagueCalendarsRefreshRequested({
    required this.generation,
    required this.requestGeneration,
    required this.emails,
    required this.start,
    required this.end,
  });

  final int generation;
  final int requestGeneration;
  final List<String> emails;
  final DateTime start;
  final DateTime end;

  @override
  List<Object?> get props => [
    generation,
    requestGeneration,
    emails,
    start,
    end,
  ];
}

/// Фоновая загрузка одного календаря коллеги.
final class _ColleagueCalendarLoadRequested extends CalendarBlocEvent {
  const _ColleagueCalendarLoadRequested(this.email, this.generation);

  final String email;
  final int generation;

  @override
  List<Object?> get props => [email, generation];
}

/// Поиск коллег в адресной книге Exchange.
final class CalendarPeopleSearchRequested extends CalendarBlocEvent {
  const CalendarPeopleSearchRequested(this.query);

  final String query;

  @override
  List<Object?> get props => [query];
}
