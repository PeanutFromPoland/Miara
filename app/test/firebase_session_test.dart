import 'dart:convert';
import 'dart:io';

import 'package:app/api/api_client.dart';
import 'package:app/data/account_controller.dart';
import 'package:app/data/account_models.dart';
import 'package:app/data/account_repository.dart';
import 'package:app/data/account_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('Firebase emulator requires an isolated local demo project', () {
    expect(
      () => FirebaseAuthConfig(
        projectId: 'live-miara',
        apiKey: '',
        emulatorUrl: 'http://127.0.0.1:19099',
      ),
      throwsFormatException,
    );
    expect(
      () => FirebaseAuthConfig(
        projectId: 'demo-miara',
        apiKey: '',
        emulatorUrl: 'http://example.test:19099',
      ),
      throwsFormatException,
    );
  });

  test(
    'unreachable Firebase during renewal preserves cached credentials',
    () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      final api = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        firebase: FirebaseAuthConfig(
          projectId: 'demo-miara',
          apiKey: '',
          emulatorUrl: 'http://127.0.0.1:$port',
        ),
      );
      addTearDown(api.close);
      final expired = ApiSession(
        sessionId: 'offline-uid',
        accessToken: 'stale-access',
        accessExpiresAt: DateTime.utc(2000),
        refreshToken: 'cached-refresh',
      );
      final changes = <ApiSession?>[];
      api.setSession(expired);
      api.addSessionListener(changes.add);
      await expectLater(
        api.getMe(),
        throwsA(
          isA<ApiException>().having(
            (error) => error.code,
            'code',
            'NETWORK_UNAVAILABLE',
          ),
        ),
      );
      expect(api.session, same(expired));
      expect(changes, isEmpty);
    },
  );

  final apiUrl = Platform.environment['MIARA_FIREBASE_TEST_API'];
  final authUrl = Platform.environment['MIARA_FIREBASE_TEST_AUTH'];
  test(
    'Firebase verification, restore, renewal, isolation and revocation on local API',
    () async {
      for (final url in [apiUrl!, authUrl!]) {
        expect(
          const {'127.0.0.1', 'localhost'}.contains(Uri.parse(url).host),
          isTrue,
        );
      }
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp(
        'miara-firebase-test-',
      );
      final store = AccountStore(
        factory: databaseFactoryFfi,
        path: '${directory.path}/data.db',
      );
      final auth = FirebaseAuthConfig(
        projectId: 'demo-miara',
        apiKey: '',
        emulatorUrl: authUrl,
      );
      final sessions = _MemorySessions();
      final otherSessions = _MemorySessions();
      final api = ApiClient(baseUrl: apiUrl, firebase: auth);
      final offlineApi = ApiClient(baseUrl: apiUrl, firebase: auth);
      final otherApi = ApiClient(baseUrl: apiUrl, firebase: auth);
      final first = AccountController(AccountRepository(api, store), sessions);
      final second = AccountController(
        AccountRepository(offlineApi, store),
        sessions,
      );
      final other = AccountController(
        AccountRepository(otherApi, store),
        otherSessions,
      );
      final admin = HttpClient();
      addTearDown(() async {
        first.dispose();
        second.dispose();
        other.dispose();
        api.close();
        offlineApi.close();
        otherApi.close();
        admin.close(force: true);
        await store.close();
        await directory.delete(recursive: true);
      });

      final prefix = newOperationId();
      final email = '$prefix-a@example.test';
      final otherEmail = '$prefix-b@example.test';
      const oldPassword = 'MiaraEmulator-Old42';
      const newPassword = 'MiaraEmulator-New42';
      final endpoint = Uri.parse(authUrl);
      final identityPath = '/identitytoolkit.googleapis.com/v1';

      Future<String> latestCode(String address, String requestType) async {
        final result = await _request(
          admin,
          endpoint.replace(path: '/emulator/v1/projects/demo-miara/oobCodes'),
        );
        final records = (result['oobCodes'] as List).cast<Map>();
        return records.lastWhere(
              (row) =>
                  row['email'] == address && row['requestType'] == requestType,
            )['oobCode']
            as String;
      }

      Future<void> verify(String address) async {
        final code = await latestCode(address, 'VERIFY_EMAIL');
        await _request(
          admin,
          endpoint.replace(
            path: '$identityPath/accounts:update',
            queryParameters: {'key': 'demo-key'},
          ),
          body: {'oobCode': code},
        );
      }

      await first.signIn(email: email, password: oldPassword, register: true);
      expect(first.sessionNotice, contains('link weryfikacyjny'));
      expect(first.activeSession, isFalse);
      expect(api.session, isNull);
      expect(sessions.entries, isEmpty);
      await first.signIn(email: email, password: oldPassword);
      expect(first.sessionErrorCode, 'EMAIL_NOT_VERIFIED');
      expect(first.activeSession, isFalse);
      await first.resendVerification(email, oldPassword);
      expect(first.sessionNotice, contains('ponownie'));
      await verify(email);
      await first.resetPassword(email);
      final resetCode = await latestCode(email, 'PASSWORD_RESET');
      await _request(
        admin,
        endpoint.replace(
          path: '$identityPath/accounts:resetPassword',
          queryParameters: {'key': 'demo-key'},
        ),
        body: {'oobCode': resetCode, 'newPassword': newPassword},
      );
      await first.signIn(email: email, password: oldPassword);
      expect(first.activeSession, isFalse);
      await first.signIn(email: email, password: newPassword);
      expect(first.activeSession, isTrue, reason: first.sessionError);
      expect(first.identity!.email, email);
      expect(await first.saveProfile(1850, ['soja']), isTrue);
      await first.synchronize();
      expect(first.cache.pending, isEmpty);

      final saved = sessions.entries[api.sessionStorageKey]!;
      expect(sessions.entries.containsKey(api.serverOrigin), isFalse);
      first.setForeground(false);
      final expired = ApiSession(
        sessionId: saved.credentials.sessionId,
        accessToken: saved.credentials.accessToken,
        accessExpiresAt: DateTime.utc(2000),
        refreshToken: saved.credentials.refreshToken,
      );
      await sessions.save(
        api.sessionStorageKey,
        StoredSession(saved.account, expired),
      );
      second.setForeground(false);
      await second.start();
      expect(second.activeSession, isTrue);
      expect(second.cache.profile?.target, 1850);
      expect(offlineApi.session!.accessExpiresAt, DateTime.utc(2000));
      final day = second.today;
      expect(
        await second.saveDiary(
          day: day,
          name: 'Syntetyczny posiłek',
          nutrition: const Nutrition({Nutrient.kcal: 125}),
        ),
        isTrue,
      );
      await second.signOut(discardPending: false);
      expect(second.activeSession, isTrue);
      expect(second.cache.pending, hasLength(1));
      second.setForeground(true);
      await second.synchronize();
      expect(second.syncError, isNull);
      expect(second.cache.pending, isEmpty);
      expect(
        offlineApi.session!.accessExpiresAt.isAfter(DateTime.now()),
        isTrue,
      );
      expect(second.cache.diaryFor(day).single.name, 'Syntetyczny posiłek');

      await other.signIn(
        email: otherEmail,
        password: newPassword,
        register: true,
      );
      await verify(otherEmail);
      await other.signIn(email: otherEmail, password: newPassword);
      await other.synchronize();
      expect(other.identity!.id, isNot(saved.account.id));
      expect(other.cache.profile, isNull);
      expect(other.cache.diaryFor(day), isEmpty);
      await other.signOut(discardPending: false);
      expect(other.activeSession, isFalse);
      expect(otherSessions.entries, isEmpty);

      second.setForeground(false);
      expect(
        await second.saveDiary(
          day: day,
          name: 'Zachowana zmiana po odwołaniu',
          nutrition: const Nutrition(),
        ),
        isTrue,
      );
      await _request(
        admin,
        endpoint.replace(
          path: '$identityPath/projects/demo-miara/accounts:update',
        ),
        body: {'localId': saved.credentials.sessionId, 'disableUser': true},
        owner: true,
      );
      second.setForeground(true);
      await second.synchronize();
      expect(second.revoked, isTrue);
      expect(second.activeSession, isFalse);
      expect(second.cache.pending, isEmpty);
      final privateScope = jsonEncode([api.serverOrigin, saved.account.id]);
      expect((await store.load(privateScope)).pending, hasLength(1));

      final linkEmail = Platform.environment['MIARA_FIREBASE_TEST_LINK_EMAIL'];
      final legacyId = Platform.environment['MIARA_FIREBASE_TEST_LINK_ID'];
      if (linkEmail != null && legacyId != null) {
        await other.signIn(
          email: linkEmail,
          password: newPassword,
          register: true,
        );
        await verify(linkEmail);
        await other.signIn(email: linkEmail, password: newPassword);
        expect(other.sessionErrorCode, 'ACCOUNT_LINK_REQUIRED');
        expect(otherApi.session, isNull);
        await other.signIn(
          email: linkEmail,
          password: newPassword,
          existingPassword: 'wrong-password',
        );
        expect(other.sessionErrorCode, 'ACCOUNT_PROOF_REQUIRED');
        expect(other.activeSession, isFalse);
        await other.signIn(
          email: linkEmail,
          password: newPassword,
          existingPassword: 'MiaraLegacyFixture-42',
        );
        await other.synchronize();
        expect(other.identity?.id, legacyId, reason: other.sessionError);
        expect(other.cache.profile?.target, 1935);
      }
    },
    skip: apiUrl == null || authUrl == null
        ? 'Podaj adresy lokalnego FastAPI i Firebase Auth Emulatora.'
        : false,
  );
}

Future<Map<String, dynamic>> _request(
  HttpClient client,
  Uri uri, {
  Map<String, Object>? body,
  bool owner = false,
}) async {
  final request = await client.openUrl(body == null ? 'GET' : 'POST', uri);
  request.followRedirects = false;
  if (owner) request.headers.set('Authorization', 'Bearer owner');
  if (body != null) {
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(body)));
  }
  final response = await request.close();
  final value = jsonDecode(await response.transform(utf8.decoder).join());
  expect(
    response.statusCode,
    200,
    reason: response.statusCode == 200 ? null : value.toString(),
  );
  return value as Map<String, dynamic>;
}

class _MemorySessions implements SessionStore {
  final entries = <String, StoredSession>{};

  @override
  Future<StoredSession?> read(String origin) async => entries[origin];
  @override
  Future<void> save(String origin, StoredSession session) async =>
      entries[origin] = session;
  @override
  Future<void> clear(String origin) async => entries.remove(origin);
}
