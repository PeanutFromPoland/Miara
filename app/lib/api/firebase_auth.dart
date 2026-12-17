part of 'api_client.dart';

class FirebaseAuthConfig {
  FirebaseAuthConfig({
    required this.projectId,
    required String apiKey,
    String emulatorUrl = '',
    this.googleServerClientId = '',
  }) : emulator = emulatorUrl.isEmpty ? null : Uri.tryParse(emulatorUrl),
       apiKey = apiKey.isEmpty && emulatorUrl.isNotEmpty ? 'demo-key' : apiKey {
    if (!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(projectId) ||
        this.apiKey.isEmpty) {
      throw const FormatException('Ustaw projekt i klucz API Firebase.');
    }
    if (emulatorUrl.isNotEmpty &&
        (const bool.fromEnvironment('dart.vm.product') ||
            !projectId.startsWith('demo-') ||
            emulator == null ||
            emulator!.scheme != 'http' ||
            !const {
              'localhost',
              '127.0.0.1',
              '::1',
              '10.0.2.2',
            }.contains(emulator!.host) ||
            emulator!.userInfo.isNotEmpty ||
            (emulator!.path.isNotEmpty && emulator!.path != '/') ||
            emulator!.hasQuery ||
            emulator!.hasFragment)) {
      throw const FormatException(
        'Emulator Firebase wymaga lokalnego adresu HTTP i projektu demo w kompilacji deweloperskiej.',
      );
    }
  }

  final String projectId;
  final String apiKey;
  final Uri? emulator;
  final String googleServerClientId;

  static FirebaseAuthConfig? fromEnvironment() {
    const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
    const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
    const emulator = String.fromEnvironment('FIREBASE_AUTH_EMULATOR_URL');
    const google = String.fromEnvironment('FIREBASE_GOOGLE_SERVER_CLIENT_ID');
    if (projectId.isEmpty &&
        apiKey.isEmpty &&
        emulator.isEmpty &&
        google.isEmpty) {
      return null;
    }
    return FirebaseAuthConfig(
      projectId: projectId,
      apiKey: apiKey,
      emulatorUrl: emulator,
      googleServerClientId: google,
    );
  }

  String get sessionNamespace =>
      'firebase:$projectId:${emulator?.origin ?? 'https'}';

  Uri endpoint(String host, String path) =>
      (emulator?.replace(path: '/$host$path') ?? Uri.https(host, path)).replace(
        queryParameters: {'key': apiKey},
      );
}

class _FirebaseAuth {
  const _FirebaseAuth(this.config, this.http);

  final FirebaseAuthConfig config;
  final HttpClient http;

  Future<ApiSession> password(
    String email,
    String password, {
    bool register = false,
  }) async => _credentials(
    await _accounts(register ? 'signUp' : 'signInWithPassword', {
      'email': email,
      'password': password,
      'returnSecureToken': true,
    }),
  );

  Future<ApiSession> google(String idToken) async {
    final result = await _accounts('signInWithIdp', {
      'requestUri': 'https://${config.projectId}.firebaseapp.com',
      'postBody': Uri(
        queryParameters: {'id_token': idToken, 'providerId': 'google.com'},
      ).query,
      'returnSecureToken': true,
    });
    if (result['needConfirmation'] == true) {
      throw const ApiException(
        statusCode: 409,
        code: 'FIREBASE_PROVIDER_CONFLICT',
        message:
            'Firebase wymaga zalogowania dotychczasową metodą dla tego adresu.',
      );
    }
    return _credentials(result);
  }

  Future<void> verifyEmail(ApiSession session) async {
    await _accounts('sendOobCode', {
      'requestType': 'VERIFY_EMAIL',
      'idToken': session.accessToken,
    });
  }

  Future<void> resetPassword(String email) async {
    try {
      await _accounts('sendOobCode', {
        'requestType': 'PASSWORD_RESET',
        'email': email,
      });
    } on ApiException catch (error) {
      if (error.code != 'EMAIL_NOT_FOUND') rethrow;
    }
  }

  Future<ApiSession> refresh(ApiSession current) async {
    final data = await _post(
      config.endpoint('securetoken.googleapis.com', '/v1/token'),
      Uri(
        queryParameters: {
          'grant_type': 'refresh_token',
          'refresh_token': current.refreshToken,
        },
      ).query,
      ContentType('application', 'x-www-form-urlencoded'),
    );
    final session = _credentials({
      'localId': data['user_id'],
      'idToken': data['id_token'],
      'refreshToken': data['refresh_token'],
      'expiresIn': data['expires_in'],
    });
    if (session.sessionId != current.sessionId) {
      throw const ApiException(
        statusCode: 0,
        code: 'INVALID_RESPONSE',
        message: 'Firebase zwrócił poświadczenia innego konta.',
      );
    }
    return session;
  }

  Future<Map<String, dynamic>> _accounts(
    String name,
    Map<String, Object> body,
  ) => _post(
    config.endpoint('identitytoolkit.googleapis.com', '/v1/accounts:$name'),
    jsonEncode(body),
    ContentType.json,
  );

  Future<Map<String, dynamic>> _post(
    Uri uri,
    String body,
    ContentType type,
  ) async {
    try {
      final request = await http
          .postUrl(uri)
          .timeout(const Duration(seconds: 5));
      request.followRedirects = false;
      request.headers.contentType = type;
      request.add(utf8.encode(body));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          request.abort();
          throw TimeoutException('Firebase');
        },
      );
      final raw = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      // Some transient failures are returned by gateways without a JSON body.
      if (response.statusCode >= 500) {
        throw const ApiException(
          statusCode: 503,
          code: 'AUTH_UNAVAILABLE',
          message: 'Firebase jest chwilowo niedostępny.',
        );
      }
      final result = jsonDecode(raw);
      if (result is! Map<String, dynamic>) throw const FormatException();
      if (response.statusCode != 200) {
        final error = result['error'];
        final reason = error is Map ? error['message'] : null;
        throw _authError(
          response.statusCode,
          reason is String ? reason.split(' : ').first : '',
        );
      }
      return result;
    } on SocketException {
      throw const ApiException(
        statusCode: 0,
        code: 'NETWORK_UNAVAILABLE',
        message: 'Brak połączenia z Firebase. Ponów próbę.',
      );
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        code: 'REQUEST_TIMEOUT',
        message: 'Firebase nie odpowiedział na czas. Ponów próbę.',
      );
    } on FormatException {
      throw const ApiException(
        statusCode: 0,
        code: 'INVALID_RESPONSE',
        message: 'Firebase zwrócił nieprawidłową odpowiedź.',
      );
    } on HttpException {
      throw const ApiException(
        statusCode: 0,
        code: 'HTTP_TRANSPORT_ERROR',
        message: 'Nie udało się odczytać odpowiedzi Firebase. Ponów próbę.',
      );
    } on HandshakeException {
      throw const ApiException(
        statusCode: 0,
        code: 'TLS_ERROR',
        message: 'Nie udało się bezpiecznie połączyć z Firebase.',
      );
    }
  }

  ApiSession _credentials(Map<String, dynamic> data) {
    final uid = data['localId'];
    final id = data['idToken'];
    final refresh = data['refreshToken'];
    final expires = int.tryParse(data['expiresIn'].toString());
    if (uid is! String ||
        uid.isEmpty ||
        id is! String ||
        id.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        expires == null ||
        expires <= 0) {
      throw const ApiException(
        statusCode: 0,
        code: 'INVALID_RESPONSE',
        message: 'Firebase zwrócił niepełne poświadczenia.',
      );
    }
    return ApiSession(
      sessionId: uid,
      accessToken: id,
      refreshToken: refresh,
      accessExpiresAt: DateTime.now().toUtc().add(Duration(seconds: expires)),
    );
  }

  ApiException _authError(int status, String reason) {
    final message = switch (reason) {
      'EMAIL_EXISTS' => 'Konto już istnieje. Zaloguj się albo wyślij ponownie link weryfikacyjny.',
      'INVALID_EMAIL' => 'Sprawdź adres email.',
      'WEAK_PASSWORD' => 'Wybierz silniejsze hasło.',
      'INVALID_LOGIN_CREDENTIALS' ||
      'INVALID_PASSWORD' ||
      'EMAIL_NOT_FOUND' => 'Nieprawidłowy email lub hasło.',
      'TOO_MANY_ATTEMPTS_TRY_LATER' ||
      'QUOTA_EXCEEDED' => 'Osiągnięto limit prób w Firebase. Spróbuj później.',
      'USER_DISABLED' ||
      'USER_NOT_FOUND' ||
      'INVALID_REFRESH_TOKEN' ||
      'TOKEN_EXPIRED' =>
        'Sesja Firebase została odwołana. Zaloguj się ponownie.',
      _ => 'Firebase odrzucił żądanie. Sprawdź konfigurację logowania lub ponów próbę.',
    };
    final revoked = const {
      'USER_DISABLED',
      'USER_NOT_FOUND',
      'INVALID_REFRESH_TOKEN',
      'TOKEN_EXPIRED',
    }.contains(reason);
    return ApiException(
      statusCode: revoked ? 401 : status,
      code: revoked
          ? 'SESSION_REVOKED'
          : (reason.isEmpty ? 'FIREBASE_ERROR' : reason),
      message: message,
    );
  }
}
