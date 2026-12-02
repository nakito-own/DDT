import '../blocs/calendar/calendar_bloc.dart';
import '../blocs/mail/mail_bloc.dart';
import '../blocs/tasks/tasks_bloc.dart';
import '../models/calendar_event.dart';
import '../models/mail_message.dart';
import '../models/task.dart';

/// Дедлайн сегодня или раньше. Закрытые и архивные задачи не считаются.
bool taskDeadlineNeedsAttention(Task task, DateTime now) {
  if (task.deleted || task.archive || task.status.isClosed) return false;
  final deadline = task.deadline;
  if (deadline == null) return false;
  final local = deadline.toLocal();
  final current = now.toLocal();
  final deadlineDay = DateTime(local.year, local.month, local.day);
  final today = DateTime(current.year, current.month, current.day);
  return !deadlineDay.isAfter(today);
}

bool tasksSectionNeedsAttention(TasksState state, {DateTime? now}) {
  final current = now ?? DateTime.now();
  for (final task in state.allTasks) {
    if (taskDeadlineNeedsAttention(task, current)) return true;
  }
  return false;
}

int _inboxUnread(MailFolders? folders) {
  if (folders == null) return 0;
  final inboxId = folders.inboxFolderId;
  if (inboxId.isEmpty) return 0;

  int? walk(List<MailFolderNode> nodes) {
    for (final node in nodes) {
      if (node.id == inboxId) return node.unreadCount;
      final nested = walk(node.children);
      if (nested != null) return nested;
    }
    return null;
  }

  return walk(folders.folders) ?? 0;
}

bool mailSectionNeedsAttention(MailState state) {
  // Строка списка — это беседа. Её isRead уже учитывает непрочитанные письма
  // внутри. Счётчик папки считает элементы и отстаёт после прочтения, а ещё
  // включает папки, которые в списке не видны.
  for (final message in state.messages) {
    if (!message.isRead) return true;
  }
  if (state.messages.isNotEmpty) return false;
  return _inboxUnread(state.folders) > 0;
}

/// Outlook помечает отмену префиксом в теме: «Canceled:» или «Отменено:».
bool eventSubjectIsCancelled(String subject) {
  final name = subject.toLowerCase();
  return name.contains('canceled') ||
      name.contains('cancelled') ||
      name.contains('отменен');
}

/// Приглашение, на которое ещё нет ответа. Отменённые встречи не считаются.
bool calendarInviteNeedsAttention(CalendarEvent event) {
  if (event.isColleague || !event.needsResponse) return false;
  return !eventSubjectIsCancelled(event.subject);
}

bool calendarSectionNeedsAttention(CalendarState state) {
  for (final event in state.events) {
    if (calendarInviteNeedsAttention(event)) return true;
  }
  return false;
}
