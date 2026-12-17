import 'dart:convert';
import 'dart:io';

import 'package:app/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late ApiClient client;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = ApiClient(baseUrl: 'http://127.0.0.1:${server.port}');
  });

  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  test('login sends JSON and operation header to the server', () async {
    String? operationKey;
    ContentType? contentType;
    Object? body;
    String? path;
    server.listen((request) async {
      path = request.uri.path;
      operationKey = request.headers.value('Idempotency-Key');
      contentType = request.headers.contentType;
      body = jsonDecode(await utf8.decoder.bind(request).join());
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'session_id': 'test-session',
          'access_token': 'test-access-token',
          'access_expires_at': '2099-01-01T00:00:00Z',
          'refresh_token': 'test-refresh-token',
        }),
      );
      await request.response.close();
    });

    final session = await client.login(
      email: 'demo@example.org',
      password: 'test-password',
    );

    expect(path, '/v1/auth/login');
    expect(operationKey, isNotEmpty);
    expect(contentType?.mimeType, 'application/json');
    expect(body, {'email': 'demo@example.org', 'password': 'test-password'});
    expect(session.accessToken, 'test-access-token');
    expect(client.session, same(session));
  });

  test(
    'authenticated write sends authorization, operation key and JSON',
    () async {
      client.setSession(
        ApiSession(
          sessionId: 'test-session',
          accessToken: 'test-access-token',
          accessExpiresAt: DateTime.utc(2099),
          refreshToken: 'test-refresh-token',
        ),
      );
      String? authorization;
      String? operationKey;
      Object? body;
      server.listen((request) async {
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        operationKey = request.headers.value('Idempotency-Key');
        body = jsonDecode(await utf8.decoder.bind(request).join());
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"version":1}');
        await request.response.close();
      });

      final profile = await client.createProfile(
        profile: {'daily_kcal_target': 2000},
        operationId: 'profile-operation',
      );

      expect(authorization, 'Bearer test-access-token');
      expect(operationKey, 'profile-operation');
      expect(body, {'daily_kcal_target': 2000});
      expect(profile['version'], 1);
    },
  );
}
