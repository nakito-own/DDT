import 'package:ddt_frontend/services/notification_ws_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the page origin when the production API address is empty', () {
    final uri = notificationWebSocketUri(
      apiUrl: '',
      pageUri: Uri.parse('https://ddt.example.com/tasks/1'),
      token: 'session token',
    );

    expect(
      uri.toString(),
      'wss://ddt.example.com/api/ews/notifications/ws?token=session+token',
    );
  });

  test('keeps an explicit local API address', () {
    final uri = notificationWebSocketUri(
      apiUrl: 'http://localhost:3000',
      pageUri: Uri.parse('http://localhost:8080/'),
      token: 'abc',
    );

    expect(
      uri.toString(),
      'ws://localhost:3000/api/ews/notifications/ws?token=abc',
    );
  });

  test('drops the page hash route from the socket address', () {
    final uri = notificationWebSocketUri(
      apiUrl: '',
      pageUri: Uri.parse('https://ddt.example.com/#/mail'),
      token: 'abc',
    );

    expect(
      uri.toString(),
      'wss://ddt.example.com/api/ews/notifications/ws?token=abc',
    );
  });
}
