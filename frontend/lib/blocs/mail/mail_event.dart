part of 'mail_bloc.dart';

sealed class MailEvent extends Equatable {
  const MailEvent();

  @override
  List<Object?> get props => [];
}

/// Очистить персональные данные почты при завершении сессии.
final class MailSessionCleared extends MailEvent {
  const MailSessionCleared();
}

/// Загрузить входящие при открытии почты.
final class MailInboxLoadRequested extends MailEvent {
  const MailInboxLoadRequested({this.showAnimation = false});

  final bool showAnimation;

  @override
  List<Object?> get props => [showAnimation];
}

/// Обновить входящие.
final class MailInboxRefreshRequested extends MailEvent {
  const MailInboxRefreshRequested({this.showAnimation = false});

  /// Показывать анимацию для обновления, инициированного пользователем.
  final bool showAnimation;

  @override
  List<Object?> get props => [showAnimation];
}

/// Подгрузить более старые письма (следующая страница).
final class MailInboxLoadMoreRequested extends MailEvent {
  const MailInboxLoadMoreRequested();
}

/// Изменить фильтр или сортировку входящих.
final class MailInboxQueryChanged extends MailEvent {
  const MailInboxQueryChanged({this.filter, this.sort, this.folderId});

  final MailInboxFilter? filter;
  final MailInboxSort? sort;
  final String? folderId;

  @override
  List<Object?> get props => [filter, sort, folderId];
}

/// Поиск по текущей папке.
final class MailSearchQueryChanged extends MailEvent {
  const MailSearchQueryChanged(this.query);

  final String query;

  @override
  List<Object?> get props => [query];
}

/// Раскрыть или свернуть беседу.
final class MailConversationToggled extends MailEvent {
  const MailConversationToggled(this.messageId);

  final String messageId;

  @override
  List<Object?> get props => [messageId];
}

enum MailQuickAction { pin, flag, unread, delete }

/// Закрепить, пометить, отметить непрочитанным или удалить письмо.
final class MailMessageActionRequested extends MailEvent {
  const MailMessageActionRequested(this.message, this.action);

  final MailMessage message;
  final MailQuickAction action;

  @override
  List<Object?> get props => [message.id, action];
}

/// Пользователь выбрал письмо из списка.
final class MailMessageSelected extends MailEvent {
  const MailMessageSelected(this.message);

  final MailMessage message;

  @override
  List<Object?> get props => [message];
}

/// Открыть письмо по id (например из push-уведомления).
final class MailOpenByIdRequested extends MailEvent {
  const MailOpenByIdRequested({required this.messageId, this.subject});

  final String messageId;
  final String? subject;

  @override
  List<Object?> get props => [messageId, subject];
}

/// Закрыть открытое письмо и вернуться к списку.
final class MailDetailClosed extends MailEvent {
  const MailDetailClosed();
}

/// Отправить новое письмо.
final class MailMessageSendRequested extends MailEvent {
  const MailMessageSendRequested({
    required this.to,
    required this.subject,
    required this.body,
    this.cc = const [],
    this.bodyType = 'HTML',
    this.attachments = const [],
  });

  final List<String> to;
  final String subject;
  final String body;
  final List<String> cc;
  final String bodyType;
  final List<MailOutgoingAttachment> attachments;

  @override
  List<Object?> get props => [
    to,
    subject,
    body,
    cc,
    bodyType,
    for (final file in attachments) '${file.name}:${file.bytes.length}',
  ];
}

// ─── Множественный выбор ──────────────────────────────────────────────────────

/// Включить режим множественного выбора (кнопка «Выделить» в аппбаре).
final class MailSelectionModeEntered extends MailEvent {
  const MailSelectionModeEntered();
}

/// Переключить наличие письма в множественном выборе.
final class MailSelectionToggled extends MailEvent {
  const MailSelectionToggled(this.messageId);

  final String messageId;

  @override
  List<Object?> get props => [messageId];
}

/// Снять весь множественный выбор и выйти из режима выбора.
final class MailSelectionCleared extends MailEvent {
  const MailSelectionCleared();
}

/// Выбрать все письма текущего списка.
final class MailSelectAllRequested extends MailEvent {
  const MailSelectAllRequested();
}

/// Пакетно отметить выбранные письма как прочитанные.
final class MailBulkMarkReadRequested extends MailEvent {
  const MailBulkMarkReadRequested();
}

// ─── Архив ────────────────────────────────────────────────────────────────────

/// Переместить письма в архив Exchange.
final class MailArchiveRequested extends MailEvent {
  const MailArchiveRequested({
    required this.messageIds,
    required this.folderId,
  });

  final List<String> messageIds;
  final String? folderId;

  @override
  List<Object?> get props => [messageIds, folderId];
}

// ─── Вложения ─────────────────────────────────────────────────────────────────

/// Зафиксировать ответ на приглашение в открытом письме.
final class MailMeetingResponseRecorded extends MailEvent {
  const MailMeetingResponseRecorded({
    required this.messageId,
    required this.responseType,
  });

  final String messageId;
  final String responseType;

  @override
  List<Object?> get props => [messageId, responseType];
}

final class MailAttachmentDownloadRequested extends MailEvent {
  const MailAttachmentDownloadRequested({
    required this.messageId,
    required this.attachment,
    required this.folderId,
  });

  final String messageId;
  final MailAttachment attachment;
  final String? folderId;

  @override
  List<Object?> get props => [messageId, attachment.id, folderId];
}
