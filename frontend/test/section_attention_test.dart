import 'package:ddt_frontend/blocs/calendar/calendar_bloc.dart';
import 'package:ddt_frontend/blocs/mail/mail_bloc.dart';
import 'package:ddt_frontend/blocs/tasks/tasks_bloc.dart';
import 'package:ddt_frontend/models/calendar_event.dart';
import 'package:ddt_frontend/models/mail_message.dart';
import 'package:ddt_frontend/models/task.dart';
import 'package:ddt_frontend/models/task_status.dart';
import 'package:ddt_frontend/utils/section_attention.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 2, 15);

  Task task({DateTime? deadline, TaskStatus status = TaskStatus.todo}) {
    return Task(
      id: 1,
      title: 'Задача',
      status: status,
      timeSet: now,
      deadline: deadline,
    );
  }

  TasksState tasksWith(Task item) {
    return TasksState(
      columns: {
        item.status: [item],
      },
    );
  }

  test('tasks attention is today or earlier, and skips closed tasks', () {
    expect(
      tasksSectionNeedsAttention(
        tasksWith(task(deadline: DateTime(2026, 12, 2, 23))),
        now: now,
      ),
      isTrue,
    );
    expect(
      tasksSectionNeedsAttention(
        tasksWith(task(deadline: DateTime(2026, 12, 1, 9))),
        now: now,
      ),
      isTrue,
    );
    expect(
      tasksSectionNeedsAttention(
        tasksWith(task(deadline: DateTime(2026, 12, 3, 9))),
        now: now,
      ),
      isFalse,
    );
    expect(
      tasksSectionNeedsAttention(
        tasksWith(
          task(deadline: DateTime(2026, 12, 1), status: TaskStatus.done),
        ),
        now: now,
      ),
      isFalse,
    );
  });

  test('mail attention follows unread messages and folder counts', () {
    const unread = MailMessage(
      id: '1',
      folderId: 'inbox',
      subject: 'Письмо',
      sender: null,
      datetimeReceived: null,
      isRead: false,
      preview: '',
    );
    expect(
      mailSectionNeedsAttention(const MailState(messages: [unread])),
      isTrue,
    );
    expect(
      mailSectionNeedsAttention(
        const MailState(
          messages: [],
          folders: MailFolders(
            inbox: 10,
            sent: 0,
            inboxFolderId: 'inbox',
            sentFolderId: 'sent',
            folders: [
              MailFolderNode(
                id: 'inbox',
                name: 'Входящие',
                totalCount: 10,
                unreadCount: 2,
                children: [],
              ),
            ],
          ),
        ),
      ),
      isTrue,
    );
    expect(
      mailSectionNeedsAttention(const MailState()),
      isFalse,
    );

    const read = MailMessage(
      id: '2',
      folderId: 'inbox',
      subject: 'Прочитано',
      sender: null,
      datetimeReceived: null,
      isRead: true,
      preview: '',
    );
    const staleFolders = MailFolders(
      inbox: 10,
      sent: 0,
      inboxFolderId: 'inbox',
      sentFolderId: 'sent',
      folders: [
        MailFolderNode(
          id: 'inbox',
          name: 'Входящие',
          totalCount: 10,
          unreadCount: 4,
          children: [],
        ),
        MailFolderNode(
          id: 'junk',
          name: 'Нежелательная почта',
          totalCount: 2,
          unreadCount: 2,
          children: [],
        ),
      ],
    );
    expect(
      mailSectionNeedsAttention(
        const MailState(messages: [read], folders: staleFolders),
      ),
      isFalse,
    );
  });

  test('calendar attention is an unanswered invite', () {
    CalendarEvent invite({required bool needsResponse}) {
      return CalendarEvent(
        id: '1',
        subject: 'Встреча',
        start: now,
        end: now.add(const Duration(hours: 1)),
        location: null,
        organizer: 'Коллега',
        needsResponse: needsResponse,
        isMeeting: true,
      );
    }

    expect(
      calendarSectionNeedsAttention(
        CalendarState(events: [invite(needsResponse: true)]),
      ),
      isTrue,
    );
    expect(
      calendarSectionNeedsAttention(
        CalendarState(events: [invite(needsResponse: false)]),
      ),
      isFalse,
    );
    expect(
      calendarSectionNeedsAttention(
        CalendarState(
          events: [
            CalendarEvent(
              id: '2',
              subject: 'Canceled: Встреча',
              start: now,
              end: now.add(const Duration(hours: 1)),
              location: null,
              organizer: 'Коллега',
              needsResponse: true,
              isMeeting: true,
            ),
            CalendarEvent(
              id: '3',
              subject: 'Отменено: Планёрка',
              start: now,
              end: now.add(const Duration(hours: 1)),
              location: null,
              organizer: 'Коллега',
              needsResponse: true,
              isMeeting: true,
            ),
          ],
        ),
      ),
      isFalse,
    );
  });

  test('reading mail lowers the folder unread count', () {
    const folders = MailFolders(
      inbox: 3,
      sent: 0,
      inboxFolderId: 'inbox',
      sentFolderId: 'sent',
      folders: [
        MailFolderNode(
          id: 'inbox',
          name: 'Входящие',
          totalCount: 3,
          unreadCount: 1,
          children: [],
        ),
      ],
    );

    expect(folders.shiftUnread('inbox', -1).unreadCount, 0);
  });
}
