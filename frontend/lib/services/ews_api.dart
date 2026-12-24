import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/app_session_device.dart';
import '../models/calendar_event.dart';
import '../models/colleague_calendar.dart';
import '../models/contact.dart';
import '../models/mail_inbox_options.dart';
import '../models/mail_message.dart';
import '../models/user_profile.dart';
import '../utils/client_device.dart';
import 'api_client.dart';
import 'attachment_download.dart';
import 'owa_client.dart';
import 'owa_extension_bridge.dart';

class EwsSession {
  const EwsSession({
    required this.email,
    required this.connected,
    required this.rememberMe,
    required this.expiresAt,
    required this.user,
  });

  final String email;
  final bool connected;
  final bool rememberMe;
  final DateTime expiresAt;
  final UserProfile user;

  factory EwsSession.fromJson(Map<String, dynamic> json) {
    return EwsSession(
      email: json['email'] as String,
      connected: json['connected'] as bool? ?? false,
      rememberMe: json['remember_me'] as bool? ?? false,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class EwsApi {
  EwsApi({ApiClient? client})
    : _client = client ?? apiClient,
      _owa = OwaClient(client ?? apiClient);

  static const _sessionRestoreTimeout = Duration(seconds: 25);

  final ApiClient _client;
  final OwaClient _owa;
  String? _accountEmail;

  Future<EwsSession> login({
    required String username,
    required String password,
    required String email,
    required bool rememberMe,
  }) async {
    final useClientOwa =
        owaExtensionBridge.isSupported &&
        await owaExtensionBridge.isAvailable();

    if (useClientOwa) {
      await owaExtensionBridge.login(
        username: username,
        password: password,
        email: email,
      );
    }

    final device = readClientDevice();
    final response = await _client.post(
      '/api/ews/auth/login',
      auth: false,
      timeout: ApiClient.loginTimeout,
      body: {
        'username': username,
        'password': password,
        'email': email,
        'remember_me': rememberMe,
        'device_name': device.name,
        'os_name': device.os,
        if (useClientOwa) 'auth_mode': 'client_owa',
      },
    );

    if (response.statusCode != 200) {
      final detail = _readError(response);
      if (response.statusCode == 401) {
        throw Exception(detail ?? 'Неверный логин или пароль');
      }
      if (response.statusCode == 502) {
        if (owaExtensionBridge.isSupported && !useClientOwa) {
          throw Exception(
            detail ??
                'Exchange с сервера недоступен. Установите расширение '
                    'Ctatyc OWA Bridge и войдите снова.',
          );
        }
        throw Exception(
          detail ??
              'Exchange временно недоступен. Проверьте VPN и попробуйте снова.',
        );
      }
      throw Exception(detail ?? 'Не удалось войти в Exchange');
    }

    final data = ApiClient.decodeMap(response);
    await _client.setSessionToken(data['session_token'] as String);
    _accountEmail = data['email'] as String?;

    return _sessionFromAuthPayload(
      data,
      rememberMe: rememberMe,
      connected: true,
    );
  }

  EwsSession _sessionFromAuthPayload(
    Map<String, dynamic> data, {
    required bool rememberMe,
    required bool connected,
  }) {
    return EwsSession(
      email: data['email'] as String,
      connected: connected,
      rememberMe: rememberMe,
      expiresAt: DateTime.parse(data['expires_at'] as String),
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<List<AppSessionDevice>> loadSessions() async {
    final device = readClientDevice();
    final response = await _client.post(
      '/api/ews/auth/sessions/current',
      body: {'device_name': device.name, 'os_name': device.os},
    );
    if (response.statusCode != 200) {
      throw Exception(
        _readError(response) ?? 'Не удалось загрузить устройства',
      );
    }
    final data = ApiClient.decodeMap(response);
    final sessions = data['sessions'];
    if (sessions is! List) return const [];
    return [
      for (final item in sessions)
        if (item is Map)
          AppSessionDevice.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<void> revokeSession(int sessionId) async {
    final response = await _client.delete('/api/ews/auth/sessions/$sessionId');
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception(_readError(response) ?? 'Не удалось завершить сессию');
    }
  }

  Future<void> logout() async {
    try {
      await _client.post('/api/ews/auth/logout');
    } finally {
      if (owaExtensionBridge.isSupported) {
        await owaExtensionBridge.logout();
      }
      _owa.clear();
      _accountEmail = null;
      await _client.clearSessionToken();
    }
  }

  Future<EwsSession?> restoreSession() async {
    final token = await _client.getSessionToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    try {
      return await _client.runSilentlyUnauthorized(
        () => fetchMe().timeout(_sessionRestoreTimeout),
      );
    } on TimeoutException {
      await _client.clearSessionToken();
      return null;
    } catch (_) {
      await _client.clearSessionToken();
      return null;
    }
  }

  Future<EwsSession?> refreshSession() async {
    final token = await _client.getSessionToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    // Client-side OWA sessions keep mail alive in the extension; backend
    // refresh may soft-fail when the VPS still cannot reach Exchange.
    final response = await _client.post('/api/ews/auth/refresh');
    if (response.statusCode != 200) {
      if (owaExtensionBridge.isSupported &&
          await owaExtensionBridge.isAvailable()) {
        return fetchMe();
      }
      return null;
    }
    final data = ApiClient.decodeMap(response);
    _accountEmail = data['email'] as String?;
    return EwsSession.fromJson(data);
  }

  Future<EwsSession> fetchMe() async {
    final response = await _client.get('/api/ews/auth/me');
    if (response.statusCode != 200) {
      throw Exception('Session is invalid');
    }
    final data = ApiClient.decodeMap(response);
    _accountEmail = data['email'] as String?;
    return EwsSession.fromJson(data);
  }

  Future<MailFolders> fetchMailFolders() {
    return _owa.fetchMailFolders();
  }

  Future<List<MailMessage>> fetchInbox({
    int limit = 50,
    int offset = 0,
    MailInboxFilter filter = MailInboxFilter.all,
    MailInboxSort sort = MailInboxSort.dateDesc,
    String? folderId,
    String? search,
  }) async {
    return _owa.fetchInbox(
      limit: limit,
      offset: offset,
      filter: filter,
      sort: sort,
      folderId: folderId,
      userEmail: _accountEmail,
      search: search,
    );
  }

  Future<List<MailMessage>> fetchConversationMessages(String conversationId) {
    return _owa.fetchConversationMessages(conversationId);
  }

  Future<void> pinMessage(String itemId, {required bool pinned}) {
    return _owa.pinMessage(itemId, pinned: pinned);
  }

  Future<void> setConversationFlag({
    required String conversationId,
    required String? folderId,
    required bool flagged,
    String? itemId,
  }) {
    return _owa.setConversationFlag(
      conversationId: conversationId,
      folderId: folderId,
      flagged: flagged,
      itemId: itemId,
    );
  }

  Future<void> markConversationUnread({
    required String conversationId,
    required String? folderId,
    String? itemId,
  }) {
    return _owa.markConversationUnread(
      conversationId: conversationId,
      folderId: folderId,
      itemId: itemId,
    );
  }

  Future<void> deleteConversation({
    required String conversationId,
    required String? folderId,
    String? itemId,
  }) {
    return _owa.deleteConversation(
      conversationId: conversationId,
      folderId: folderId,
      itemId: itemId,
    );
  }

  Future<MailMessage> fetchMessage(
    String messageId, {
    bool markRead = true,
    String? folderId,
    bool includeMeeting = false,
  }) {
    return _owa.fetchMessage(
      messageId,
      markRead: markRead,
      folderId: folderId,
      includeMeeting: includeMeeting,
    );
  }

  Future<void> markMessageRead(String messageId, {String? folderId}) {
    return _owa.markMessageRead(messageId);
  }

  Future<void> sendMail({
    required List<String> to,
    required String subject,
    required String body,
    List<String> cc = const [],
    String bodyType = 'HTML',
    List<MailOutgoingAttachment> attachments = const [],
  }) {
    return _owa.sendMail(
      to: to,
      subject: subject,
      body: body,
      cc: cc,
      bodyType: bodyType,
      attachments: attachments,
    );
  }

  Future<void> downloadAttachment(
    String messageId, {
    required String attachmentId,
    required String filename,
    required String contentType,
    String? folderId,
  }) async {
    final bytes = await _owa.fetchAttachmentBytes(attachmentId);
    await downloadBytes(
      bytes: Uint8List.fromList(bytes),
      filename: filename,
      mimeType: contentType,
    );
  }

  Future<MailArchiveResult> archiveMessages(
    List<String> messageIds, {
    String? folderId,
  }) {
    return _owa.archiveMessages(messageIds);
  }

  Future<List<CalendarEvent>> fetchCalendarEvents({
    DateTime? start,
    DateTime? end,
  }) {
    return _owa.fetchCalendarEvents(start: start, end: end);
  }

  Future<CalendarEvent> fetchCalendarEventDetail(CalendarEvent event) {
    return _owa.fetchCalendarEventDetail(event);
  }

  Future<CalendarEvent> createCalendarEvent({
    required String subject,
    required DateTime start,
    required DateTime end,
    String? location,
    String? body,
    List<CalendarPerson> attendees = const [],
  }) {
    return _owa.createCalendarEvent(
      subject: subject,
      start: start,
      end: end,
      location: location,
      body: body,
      attendees: attendees,
    );
  }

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
    final response = await _client.post(
      '/api/owa/calendar/events/update',
      body: {
        'event_id': eventId,
        'subject': subject,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'location': location ?? '',
        'body': body ?? '',
        'attendees': [
          for (final person in attendees)
            {'email': person.email, 'display_name': person.displayName},
        ],
        'optional_attendees': [
          for (final person in optionalAttendees)
            {'email': person.email, 'display_name': person.displayName},
        ],
        'is_meeting': isMeeting,
        'sync_details': syncDetails,
      },
    );
    if (response.statusCode != 200) {
      throw Exception(_readError(response) ?? 'Не удалось сохранить событие');
    }
    final data = ApiClient.decodeMap(response);
    return CalendarEvent(
      id: data['id'] as String? ?? eventId,
      subject: data['subject'] as String? ?? subject,
      start: data['start'] != null
          ? DateTime.parse(data['start'] as String)
          : start,
      end: data['end'] != null ? DateTime.parse(data['end'] as String) : end,
      location: data['location'] as String? ?? location,
      organizer: null,
      isMeeting: data['is_meeting'] as bool? ?? isMeeting,
      body: body,
    );
  }

  Future<void> deleteCalendarEvent(String eventId) async {
    final response = await _client.post(
      '/api/owa/calendar/events/delete',
      body: {'event_id': eventId},
    );
    if (response.statusCode != 200) {
      throw Exception(_readError(response) ?? 'Не удалось удалить событие');
    }
  }

  Future<CalendarEvent> respondToCalendarEvent(
    String eventId,
    CalendarEventResponseAction action,
  ) {
    return _owa.respondToCalendarEvent(eventId, action);
  }

  Future<String> respondToMeetingRequest(
    String messageId,
    CalendarEventResponseAction action,
  ) {
    return _owa.respondToMeetingRequest(messageId, action);
  }

  Future<List<CalendarPerson>> searchCalendarPeople(String query) {
    return _owa.searchCalendarPeople(query, ownEmail: _accountEmail);
  }

  Future<ColleagueCalendar> fetchColleagueCalendar({
    required String email,
    required int colorIndex,
    bool enabled = true,
    DateTime? start,
    DateTime? end,
  }) {
    return _owa.fetchColleagueCalendar(
      email: email,
      colorIndex: colorIndex,
      enabled: enabled,
      start: start,
      end: end,
      ownEmail: _accountEmail,
    );
  }

  Future<List<ColleagueCalendar>> fetchColleagueCalendars({
    required List<ColleagueCalendar> calendars,
    DateTime? start,
    DateTime? end,
  }) {
    if (calendars.isEmpty) return Future.value(const []);
    return _owa.fetchColleagueCalendars(
      calendars: calendars,
      start: start,
      end: end,
      ownEmail: _accountEmail,
    );
  }

  Future<List<Contact>> fetchContacts({int limit = 100, String search = ''}) {
    return _owa.fetchContacts(limit: limit, search: search);
  }

  Future<List<ContactDirectory>> fetchContactDirectories() {
    return _owa.fetchContactDirectories();
  }

  Future<ContactFindResult> findPeople({
    required ContactDirectory directory,
    String query = '',
    int offset = 0,
    int limit = 50,
  }) {
    return _owa.findPeople(
      directory: directory,
      query: query,
      offset: offset,
      limit: limit,
    );
  }

  Future<Contact> fetchPersona(String personaId) {
    return _owa.fetchPersona(personaId);
  }

  Future<ContactOrganization> fetchOrganizationHierarchy({
    required String email,
    String? galObjectGuid,
  }) {
    return _owa.fetchOrganizationHierarchy(
      email: email,
      galObjectGuid: galObjectGuid,
    );
  }

  Future<List<String>> fetchPersonaNotes(String personaId) {
    return _owa.fetchPersonaNotes(personaId);
  }

  Future<Uint8List?> fetchPersonaPhoto({
    required String personId,
    String? email,
    String? adObjectId,
    String size = 'HR96x96',
  }) {
    return _owa.fetchPersonaPhoto(
      personId: personId,
      email: email,
      adObjectId: adObjectId,
      size: size,
    );
  }

  String? _readError(http.Response response) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map) return data['detail']?.toString();
    } catch (_) {
      return null;
    }
    return null;
  }
}

final ewsApi = EwsApi();
