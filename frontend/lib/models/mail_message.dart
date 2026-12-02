import 'calendar_event.dart';

class MailAttachment {
  const MailAttachment({
    required this.id,
    required this.name,
    required this.size,
    required this.contentType,
  });

  final String id;
  final String name;
  final int size;
  final String contentType;

  factory MailAttachment.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    if (id == null || id.isEmpty) {
      throw FormatException('Mail attachment id is missing');
    }
    return MailAttachment(
      id: id,
      name: json['name'] as String? ?? 'attachment',
      size: (json['size'] as num?)?.toInt() ?? 0,
      contentType:
          json['content_type'] as String? ?? 'application/octet-stream',
    );
  }

  String get displaySize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(0)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// File the user attaches while composing. Bytes stay on the client until send.
class MailOutgoingAttachment {
  const MailOutgoingAttachment({
    required this.name,
    required this.bytes,
    required this.contentType,
  });

  final String name;
  final List<int> bytes;
  final String contentType;

  String get displaySize {
    final size = bytes.length;
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(0)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class MailArchiveResult {
  const MailArchiveResult({required this.archivedIds, required this.errors});

  final List<String> archivedIds;
  final Map<String, String> errors;

  factory MailArchiveResult.fromJson(Map<String, dynamic> json) {
    return MailArchiveResult(
      archivedIds: (json['archived_ids'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      errors: (json['errors'] as Map<String, dynamic>? ?? const {}).map(
        (k, v) => MapEntry(k, v.toString()),
      ),
    );
  }
}

class MailMessage {
  const MailMessage({
    required this.id,
    required this.folderId,
    required this.subject,
    required this.sender,
    required this.datetimeReceived,
    required this.isRead,
    required this.preview,
    this.hasAttachments = false,
    this.body,
    this.bodyType = 'text',
    this.attachments = const [],
    this.detailLoaded = false,
    this.conversationId,
    this.messageCount = 1,
    this.isPinned = false,
    this.isFlagged = false,
    this.isExpanded = false,
    this.isExpanding = false,
    this.thread = const [],
    this.senderEmail,
    this.itemClasses = const [],
    this.meeting,
  });

  final String id;
  final String folderId;
  final String subject;
  final String? sender;
  final String? senderEmail;
  final DateTime? datetimeReceived;
  final bool isRead;
  final String preview;
  final bool hasAttachments;
  final String? body;
  final String bodyType;
  final List<MailAttachment> attachments;
  final bool detailLoaded;
  final String? conversationId;
  final int messageCount;
  final bool isPinned;
  final bool isFlagged;
  final bool isExpanded;
  final bool isExpanding;
  final List<MailMessage> thread;
  final List<String> itemClasses;
  final MailMeetingInvite? meeting;

  bool get canExpand => messageCount > 1 || thread.length > 1;

  bool get expectsMeetingInvite =>
      meeting != null || itemClasses.any(isMailMeetingClass);

  factory MailMessage.fromJson(Map<String, dynamic> json) {
    final attachments = <MailAttachment>[];
    for (final entry in json['attachments'] as List<dynamic>? ?? const []) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        attachments.add(MailAttachment.fromJson(entry));
      } catch (_) {
        // Skip malformed attachment entries instead of failing the whole message.
      }
    }

    return MailMessage(
      id: json['id'] as String,
      folderId: json['folder_id'] as String? ?? '',
      subject: json['subject'] as String? ?? '(без темы)',
      sender: json['sender'] as String?,
      senderEmail: json['sender_email'] as String?,
      datetimeReceived: json['datetime_received'] != null
          ? DateTime.parse(json['datetime_received'] as String)
          : null,
      isRead: json['is_read'] as bool? ?? false,
      preview: json['preview'] as String? ?? '',
      hasAttachments: json['has_attachments'] as bool? ?? false,
      body: json['body'] as String?,
      bodyType: json['body_type'] as String? ?? 'text',
      attachments: attachments,
      detailLoaded: json['body'] != null,
    );
  }

  MailMessage copyWith({
    String? id,
    String? folderId,
    String? subject,
    String? sender,
    String? senderEmail,
    DateTime? datetimeReceived,
    bool? isRead,
    String? preview,
    bool? hasAttachments,
    String? body,
    String? bodyType,
    List<MailAttachment>? attachments,
    bool? detailLoaded,
    String? conversationId,
    int? messageCount,
    bool? isPinned,
    bool? isFlagged,
    bool? isExpanded,
    bool? isExpanding,
    List<MailMessage>? thread,
    List<String>? itemClasses,
    MailMeetingInvite? meeting,
  }) {
    return MailMessage(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      subject: subject ?? this.subject,
      sender: sender ?? this.sender,
      senderEmail: senderEmail ?? this.senderEmail,
      datetimeReceived: datetimeReceived ?? this.datetimeReceived,
      isRead: isRead ?? this.isRead,
      preview: preview ?? this.preview,
      hasAttachments: hasAttachments ?? this.hasAttachments,
      body: body ?? this.body,
      bodyType: bodyType ?? this.bodyType,
      attachments: attachments ?? this.attachments,
      detailLoaded: detailLoaded ?? this.detailLoaded,
      conversationId: conversationId ?? this.conversationId,
      messageCount: messageCount ?? this.messageCount,
      isPinned: isPinned ?? this.isPinned,
      isFlagged: isFlagged ?? this.isFlagged,
      isExpanded: isExpanded ?? this.isExpanded,
      isExpanding: isExpanding ?? this.isExpanding,
      thread: thread ?? this.thread,
      itemClasses: itemClasses ?? this.itemClasses,
      meeting: meeting ?? this.meeting,
    );
  }
}

enum MailMeetingKind { request, canceled }

bool isMailMeetingClass(String itemClass) {
  return itemClass.startsWith('IPM.Schedule.Meeting.Request') ||
      itemClass.startsWith('IPM.Schedule.Meeting.Canceled');
}

/// Calendar metadata attached to an OWA meeting invitation or cancellation.
class MailMeetingInvite {
  const MailMeetingInvite({
    required this.kind,
    required this.subject,
    required this.start,
    required this.end,
    required this.location,
    required this.organizer,
    this.organizerEmail,
    this.responseType,
    this.isOrganizer = false,
    this.isCancelled = false,
    this.isRecurring = false,
    this.responseRequested = true,
    this.calendarItemId,
    this.busyStatus,
    this.attendees = const [],
  });

  final MailMeetingKind kind;
  final String subject;
  final DateTime? start;
  final DateTime? end;
  final String? location;
  final String? organizer;
  final String? organizerEmail;
  final String? responseType;
  final bool isOrganizer;
  final bool isCancelled;
  final bool isRecurring;
  final bool responseRequested;
  final String? calendarItemId;
  final String? busyStatus;
  final List<CalendarAttendee> attendees;

  bool get canRespond =>
      kind == MailMeetingKind.request &&
      !isCancelled &&
      !isOrganizer &&
      responseRequested;

  bool get needsResponse {
    if (!canRespond) return false;
    return responseType == null ||
        responseType == 'None' ||
        responseType == 'Unknown' ||
        responseType == 'NoResponseReceived';
  }

  CalendarEvent toCalendarEvent({
    required String id,
    String? body,
    String bodyType = 'text',
  }) {
    final response = isOrganizer
        ? 'Organizer'
        : (responseType == null || responseType == 'None'
              ? 'NoResponseReceived'
              : responseType);
    return CalendarEvent(
      id: id,
      subject: subject,
      start: start,
      end: end,
      location: location,
      organizer: organizer,
      organizerEmail: organizerEmail,
      myResponseType: response,
      isMeeting: true,
      isResponseRequested: responseRequested,
      needsResponse: needsResponse,
      busyStatus: busyStatus,
      body: body,
      bodyType: bodyType,
      attendees: attendees,
      detailLoaded: true,
      isRecurring: isRecurring,
    );
  }

  MailMeetingInvite copyWith({String? responseType}) {
    return MailMeetingInvite(
      kind: kind,
      subject: subject,
      start: start,
      end: end,
      location: location,
      organizer: organizer,
      organizerEmail: organizerEmail,
      responseType: responseType ?? this.responseType,
      isOrganizer: isOrganizer,
      isCancelled: isCancelled,
      isRecurring: isRecurring,
      responseRequested: responseRequested,
      calendarItemId: calendarItemId,
      busyStatus: busyStatus,
      attendees: attendees,
    );
  }
}

class MailFolders {
  const MailFolders({
    required this.inbox,
    required this.sent,
    required this.inboxFolderId,
    required this.sentFolderId,
    required this.folders,
  });

  final int inbox;
  final int sent;
  final String inboxFolderId;
  final String sentFolderId;
  final List<MailFolderNode> folders;

  factory MailFolders.fromJson(Map<String, dynamic> json) {
    return MailFolders(
      inbox: json['inbox'] as int? ?? 0,
      sent: json['sent'] as int? ?? 0,
      inboxFolderId: json['inbox_folder_id'] as String? ?? '',
      sentFolderId: json['sent_folder_id'] as String? ?? '',
      folders: (json['folders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MailFolderNode.fromJson)
          .toList(),
    );
  }

  /// Сдвигает [MailFolderNode.unreadCount] папки после локальной пометки
  /// письма прочитанным или непрочитанным, пока сервер не пришлёт новые счётчики.
  MailFolders shiftUnread(String folderId, int delta) {
    if (delta == 0 || folderId.isEmpty) return this;
    return MailFolders(
      inbox: inbox,
      sent: sent,
      inboxFolderId: inboxFolderId,
      sentFolderId: sentFolderId,
      folders: [
        for (final node in folders) node.shiftUnread(folderId, delta),
      ],
    );
  }

  int get unreadCount {
    var total = 0;
    for (final node in folders) {
      total += node.unreadCountIncludingChildren;
    }
    return total;
  }
}

class MailFolderNode {
  const MailFolderNode({
    required this.id,
    required this.name,
    required this.totalCount,
    required this.unreadCount,
    required this.children,
  });

  final String id;
  final String name;
  final int totalCount;
  final int unreadCount;
  final List<MailFolderNode> children;

  factory MailFolderNode.fromJson(Map<String, dynamic> json) {
    return MailFolderNode(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Без имени',
      totalCount: json['total_count'] as int? ?? 0,
      unreadCount: json['unread_count'] as int? ?? 0,
      children: (json['children'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MailFolderNode.fromJson)
          .toList(),
    );
  }

  int get unreadCountIncludingChildren {
    var total = unreadCount;
    for (final child in children) {
      total += child.unreadCountIncludingChildren;
    }
    return total;
  }

  MailFolderNode shiftUnread(String folderId, int delta) {
    final nextChildren = [
      for (final child in children) child.shiftUnread(folderId, delta),
    ];
    final nextCount = id == folderId
        ? (unreadCount + delta).clamp(0, 1 << 30)
        : unreadCount;
    return MailFolderNode(
      id: id,
      name: name,
      totalCount: totalCount,
      unreadCount: nextCount,
      children: nextChildren,
    );
  }
}
