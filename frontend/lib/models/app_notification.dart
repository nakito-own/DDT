enum AppNotificationCategory {
  newMail('new_mail'),
  mailUpdated('mail_updated'),
  calendarUpdated('calendar_updated'),
  calendarReminder('calendar_reminder'),
  taskAssigned('task_assigned'),
  taskUpdated('task_updated'),
  system('system');

  const AppNotificationCategory(this.apiValue);

  final String apiValue;

  static AppNotificationCategory fromApi(String value) {
    return AppNotificationCategory.values.firstWhere(
      (item) => item.apiValue == value,
      orElse: () => AppNotificationCategory.system,
    );
  }
}

enum AppNotificationTarget { mail, calendar, task, none }

class CalendarEventNotice {
  const CalendarEventNotice({
    this.subject = '',
    this.agenda = '',
    this.agendaType = 'text',
    this.location = '',
    this.start,
    this.end,
  });

  final String subject;
  final String agenda;
  final String agendaType;
  final String location;
  final DateTime? start;
  final DateTime? end;

  bool get hasAgenda => agenda.trim().isNotEmpty;

  factory CalendarEventNotice.fromJson(Map<String, dynamic> json) {
    final startRaw = json['start'];
    final endRaw = json['end'];
    return CalendarEventNotice(
      subject: json['subject'] as String? ?? '',
      agenda: json['agenda'] as String? ?? '',
      agendaType: json['agenda_type'] as String? ?? 'text',
      location: json['location'] as String? ?? '',
      start: startRaw == null ? null : DateTime.parse(startRaw as String),
      end: endRaw == null ? null : DateTime.parse(endRaw as String),
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.timestamp,
    this.itemId,
    this.read = false,
    this.targetKind,
    this.taskKey,
    this.spaceKey,
    this.focusAt,
    this.matchSubject,
    this.silent = false,
    this.calendarEvent,
  });

  final String id;
  final AppNotificationCategory category;
  final String title;
  final String body;
  final DateTime timestamp;
  final String? itemId;
  final bool read;
  final String? targetKind;
  final String? taskKey;
  final String? spaceKey;
  final DateTime? focusAt;
  final String? matchSubject;
  final bool silent;
  final CalendarEventNotice? calendarEvent;

  bool get isCalendarEvent =>
      category == AppNotificationCategory.calendarUpdated ||
      category == AppNotificationCategory.calendarReminder;

  /// Карточка справа снизу: за 10 минут до начала.
  bool get isCalendarReminder =>
      category == AppNotificationCategory.calendarReminder;

  AppNotificationTarget get target {
    switch (targetKind) {
      case 'mail':
        return AppNotificationTarget.mail;
      case 'calendar':
        return AppNotificationTarget.calendar;
      case 'task':
        return AppNotificationTarget.task;
      default:
        break;
    }
    switch (category) {
      case AppNotificationCategory.newMail:
      case AppNotificationCategory.mailUpdated:
        return AppNotificationTarget.mail;
      case AppNotificationCategory.calendarUpdated:
      case AppNotificationCategory.calendarReminder:
        return AppNotificationTarget.calendar;
      case AppNotificationCategory.taskAssigned:
      case AppNotificationCategory.taskUpdated:
        return AppNotificationTarget.task;
      case AppNotificationCategory.system:
        return AppNotificationTarget.none;
    }
  }

  bool get opensObject {
    if (target == AppNotificationTarget.none) return false;
    if (taskKey != null && taskKey!.isNotEmpty) return true;
    return itemId != null && itemId!.isNotEmpty;
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final focusRaw = json['focus_at'];
    final noticeRaw = json['calendar_event'];
    return AppNotification(
      id: json['id'] as String,
      category: AppNotificationCategory.fromApi(
        json['category'] as String? ?? 'system',
      ),
      title: json['title'] as String? ?? 'Уведомление',
      body: json['body'] as String? ?? '',
      timestamp: DateTime.parse(json['timestamp'] as String),
      itemId: json['item_id'] as String?,
      targetKind: json['target_kind'] as String?,
      taskKey: json['task_key'] as String?,
      spaceKey: json['space_key'] as String?,
      focusAt: focusRaw == null ? null : DateTime.parse(focusRaw as String),
      matchSubject: json['match_subject'] as String?,
      silent: json['silent'] == true,
      calendarEvent: noticeRaw is Map
          ? CalendarEventNotice.fromJson(Map<String, dynamic>.from(noticeRaw))
          : null,
    );
  }

  /// Поля, по которым клик по системному уведомлению открывает объект.
  /// Длинное тело обрезается: payload уходит в URL, если окна ещё нет.
  Map<String, dynamic> toLaunchJson() {
    final trimmedBody = body.length > 240 ? body.substring(0, 240) : body;
    return {
      'id': id,
      'category': category.apiValue,
      'title': title,
      'body': trimmedBody,
      'timestamp': timestamp.toUtc().toIso8601String(),
      if (itemId != null) 'item_id': itemId,
      if (targetKind != null) 'target_kind': targetKind,
      if (taskKey != null) 'task_key': taskKey,
      if (spaceKey != null) 'space_key': spaceKey,
      if (focusAt != null) 'focus_at': focusAt!.toUtc().toIso8601String(),
      if (matchSubject != null) 'match_subject': matchSubject,
      'silent': silent,
    };
  }

  AppNotification markRead() => AppNotification(
    id: id,
    category: category,
    title: title,
    body: body,
    timestamp: timestamp,
    itemId: itemId,
    read: true,
    targetKind: targetKind,
    taskKey: taskKey,
    spaceKey: spaceKey,
    focusAt: focusAt,
    matchSubject: matchSubject,
    silent: silent,
    calendarEvent: calendarEvent,
  );
}
