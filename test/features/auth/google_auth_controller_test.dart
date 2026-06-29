import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
import 'package:threaded_calendar/app/app_config.dart';
import 'package:threaded_calendar/features/auth/google_auth_controller.dart';
import 'package:threaded_calendar/features/auth/google_auth_gateway.dart';

void main() {
  test('config reports sample mode when Supabase values are missing', () {
    const config = AppConfig(supabaseUrl: '', supabaseAnonKey: '');

    expect(config.isSupabaseConfigured, isFalse);
    expect(config.modeLabel, 'Sample mode');
  });

  test('config reports Supabase mode when values are present', () {
    const config = AppConfig(
      supabaseUrl: 'https://project.supabase.co',
      supabaseAnonKey: 'anon-key',
    );

    expect(config.isSupabaseConfigured, isTrue);
    expect(config.modeLabel, 'Google sync');
  });

  test(
    'connect requests exact Google scopes and offline refresh access',
    () async {
      final gateway = _FakeGoogleAuthGateway();
      final controller = GoogleAuthController(gateway);

      await controller.connect(redirectTo: 'http://127.0.0.1:56691/');

      final request = gateway.signInRequests.single;
      expect(request.redirectTo, 'http://127.0.0.1:56691/');
      expect(
        request.scopes,
        'https://www.googleapis.com/auth/calendar.calendarlist.readonly '
        'https://www.googleapis.com/auth/calendar.events.owned '
        'https://www.googleapis.com/auth/tasks',
      );
      expect(request.queryParams, {
        'access_type': 'offline',
        'prompt': 'consent',
      });
      expect(
        gateway.launchedUrls.single,
        Uri.parse('https://auth.example/google'),
      );
    },
  );

  test(
    'Supabase gateway factory builds Google OAuth URL without PKCE storage',
    () async {
      final gateway = SupabaseGoogleAuthGateway.fromConfig(
        supabaseUrl: 'https://project.supabase.co',
        supabaseAnonKey: 'anon-key',
      );

      final url = await gateway.googleOAuthUrl(
        redirectTo: 'http://127.0.0.1:56691/',
        scopes: GoogleAuthController.requiredScopes.join(' '),
        queryParams: const {'access_type': 'offline', 'prompt': 'consent'},
      );

      expect(url.origin, 'https://project.supabase.co');
      expect(url.path, '/auth/v1/authorize');
      expect(url.queryParameters['provider'], 'google');
      expect(url.queryParameters['redirect_to'], 'http://127.0.0.1:56691/');
      expect(
        url.queryParameters['scopes'],
        GoogleAuthController.requiredScopes.join(' '),
      );
      expect(url.queryParameters['access_type'], 'offline');
      expect(url.queryParameters['prompt'], 'consent');
      expect(url.queryParameters, isNot(contains('flow_type')));
      expect(url.queryParameters, isNot(contains('code_challenge')));
      expect(url.queryParameters, isNot(contains('code_challenge_method')));
    },
  );

  test('Supabase gateway keeps callback session transient', () async {
    final server = await _serveSupabaseAuthUser();
    final client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anon-key',
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    final gateway = SupabaseGoogleAuthGateway(client);

    final session = await gateway.sessionFromCallback(
      Uri.parse(
        'http://127.0.0.1:56691/'
        '#access_token=supabase-jwt'
        '&expires_in=3600'
        '&refresh_token=supabase-refresh'
        '&token_type=bearer'
        '&provider_token=google-access'
        '&provider_refresh_token=google-refresh',
      ),
    );

    expect(session?.supabaseAccessToken, 'supabase-jwt');
    expect(session?.supabaseRefreshToken, 'supabase-refresh');
    expect(session?.providerToken, 'google-access');
    expect(session?.providerRefreshToken, 'google-refresh');
    expect(client.auth.currentSession, isNull);
  });

  test(
    'Supabase gateway restores a usable Supabase session without provider tokens',
    () async {
      final server = await _serveSupabaseAuthUser();
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'anon-key',
        authOptions: const AuthClientOptions(
          authFlowType: AuthFlowType.implicit,
        ),
      );
      final gateway = SupabaseGoogleAuthGateway(client);
      final accessToken = _rawJwt({
        'sub': 'user-1',
        'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'iat': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      });

      final session = await gateway.sessionFromCallback(
        Uri.parse(
          'http://127.0.0.1:56691/'
          '#access_token=$accessToken'
          '&expires_in=3600'
          '&refresh_token=supabase-refresh'
          '&token_type=bearer'
          '&provider_token=google-access'
          '&provider_refresh_token=google-refresh',
        ),
      );
      await gateway.restoreSupabaseSession(
        accessToken: session!.supabaseAccessToken,
        refreshToken: session.supabaseRefreshToken,
      );

      expect(client.auth.currentUser?.id, 'user-1');
      expect(client.auth.currentSession?.providerToken, isNull);
      expect(client.auth.currentSession?.providerRefreshToken, isNull);
    },
  );

  test(
    'Supabase gateway rejects PKCE code callbacks before Supabase parsing',
    () async {
      final gateway = SupabaseGoogleAuthGateway(
        SupabaseClient('https://project.supabase.co', 'anon-key'),
      );

      for (final uri in <Uri>[
        Uri.parse('http://127.0.0.1:56691/?code=pkce-code'),
        Uri.parse('http://127.0.0.1:56691/#code=pkce-code'),
      ]) {
        expect(await gateway.sessionFromCallback(uri), isNull);
      }
    },
  );

  test(
    'Supabase gateway authorizes bootstrap with callback session JWT',
    () async {
      final requestCompleter = Completer<HttpRequest>();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      unawaited(() async {
        final request = await server.first;
        requestCompleter.complete(request);
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'ok': true}));
        await request.response.close();
      }());
      final gateway = SupabaseGoogleAuthGateway(
        SupabaseClient(
          'http://127.0.0.1:${server.port}',
          'anon-key',
          authOptions: const AuthClientOptions(
            authFlowType: AuthFlowType.implicit,
          ),
        ),
      );

      final result = await gateway.bootstrapGoogleTokens(
        supabaseAccessToken: 'supabase-jwt',
        body: {
          'providerToken': 'google-access',
          'providerRefreshToken': 'google-refresh',
          'requiredScopes': GoogleAuthController.requiredScopes,
        },
      );
      final request = await requestCompleter.future;

      expect(result.status, GoogleAuthBootstrapStatus.ok);
      expect(request.method, 'POST');
      expect(request.uri.path, '/functions/v1/google-token-bootstrap');
      expect(
        request.headers.value(HttpHeaders.authorizationHeader),
        'Bearer supabase-jwt',
      );
    },
  );

  test(
    'callback sends transient provider tokens to bootstrap function',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          supabaseRefreshToken: 'supabase-refresh',
          providerToken: 'google-access',
          providerRefreshToken: 'google-refresh',
          expiresIn: 3600,
        );
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.connected);
      expect(gateway.bootstrapAccessTokens.single, 'supabase-jwt');
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
      expect(gateway.restoreAccessTokens, ['supabase-jwt']);
      expect(gateway.restoreRefreshTokens, ['supabase-refresh']);
    },
  );

  test(
    'callback reports reconnect when provider refresh token is missing',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          supabaseRefreshToken: 'supabase-refresh',
          providerToken: 'google-access',
          providerRefreshToken: null,
          expiresIn: 3600,
        );
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.reconnectNeeded);
      expect(gateway.bootstrapBodies, isEmpty);
      expect(gateway.restoreRefreshTokens, isEmpty);
    },
  );

  test(
    'callback reports reconnect when provider token is missing or blank',
    () async {
      for (final providerToken in <String?>[null, '  ']) {
        final gateway = _FakeGoogleAuthGateway()
          ..callbackSession = GoogleAuthSession(
            supabaseAccessToken: 'supabase-jwt',
            supabaseRefreshToken: 'supabase-refresh',
            providerToken: providerToken,
            providerRefreshToken: 'google-refresh',
            expiresIn: 3600,
          );
        final controller = GoogleAuthController(gateway);

        final state = await controller.handleCallback(
          Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
        );

        expect(state, GoogleConnectionState.reconnectNeeded);
        expect(gateway.bootstrapBodies, isEmpty);
        expect(gateway.restoreRefreshTokens, isEmpty);
      }
    },
  );

  test(
    'callback reports reconnect when provider refresh token is blank',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          supabaseRefreshToken: 'supabase-refresh',
          providerToken: 'google-access',
          providerRefreshToken: '  ',
          expiresIn: 3600,
        );
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.reconnectNeeded);
      expect(gateway.bootstrapBodies, isEmpty);
      expect(gateway.restoreRefreshTokens, isEmpty);
    },
  );

  test('callback reports signed out when no session is returned', () async {
    final gateway = _FakeGoogleAuthGateway();
    final controller = GoogleAuthController(gateway);

    final state = await controller.handleCallback(
      Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
    );

    expect(state, GoogleConnectionState.signedOut);
    expect(gateway.bootstrapBodies, isEmpty);
  });

  test(
    'callback reports signed out for PKCE code callback without bootstrap',
    () async {
      final gateway = _CallbackParsingProbeGateway(
        SupabaseGoogleAuthGateway(
          SupabaseClient('https://project.supabase.co', 'anon-key'),
        ),
      );
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/?code=pkce-code'),
      );

      expect(state, GoogleConnectionState.signedOut);
      expect(gateway.bootstrapBodies, isEmpty);
    },
  );

  test(
    'callback reports reconnect when bootstrap function requires reconnect',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          supabaseRefreshToken: 'supabase-refresh',
          providerToken: 'google-access',
          providerRefreshToken: 'google-refresh',
          expiresIn: 3600,
        )
        ..bootstrapResult = const GoogleAuthBootstrapResult.reconnectNeeded();
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.reconnectNeeded);
      expect(gateway.bootstrapAccessTokens.single, 'supabase-jwt');
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
      expect(gateway.restoreRefreshTokens, isEmpty);
    },
  );

  test(
    'callback reports failed when bootstrap function rejects without reconnect',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          supabaseRefreshToken: 'supabase-refresh',
          providerToken: 'google-access',
          providerRefreshToken: 'google-refresh',
          expiresIn: 3600,
        )
        ..bootstrapResult = const GoogleAuthBootstrapResult.failed();
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.failed);
      expect(gateway.bootstrapAccessTokens.single, 'supabase-jwt');
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
      expect(gateway.restoreRefreshTokens, isEmpty);
    },
  );

  test('callback reports failed when bootstrap function throws', () async {
    final gateway = _FakeGoogleAuthGateway()
      ..callbackSession = const GoogleAuthSession(
        supabaseAccessToken: 'supabase-jwt',
        supabaseRefreshToken: 'supabase-refresh',
        providerToken: 'google-access',
        providerRefreshToken: 'google-refresh',
        expiresIn: 3600,
      )
      ..bootstrapException = StateError('Bootstrap failed');
    final controller = GoogleAuthController(gateway);

    final state = await controller.handleCallback(
      Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
    );

    expect(state, GoogleConnectionState.failed);
    expect(gateway.bootstrapAccessTokens.single, 'supabase-jwt');
    expect(gateway.bootstrapBodies.single, {
      'providerToken': 'google-access',
      'providerRefreshToken': 'google-refresh',
      'requiredScopes': GoogleAuthController.requiredScopes,
    });
    expect(gateway.restoreRefreshTokens, isEmpty);
  });

  test('callback reports failed when Supabase session restore fails', () async {
    final gateway = _FakeGoogleAuthGateway()
      ..callbackSession = const GoogleAuthSession(
        supabaseAccessToken: 'supabase-jwt',
        supabaseRefreshToken: 'supabase-refresh',
        providerToken: 'google-access',
        providerRefreshToken: 'google-refresh',
        expiresIn: 3600,
      )
      ..restoreException = StateError('Restore failed');
    final controller = GoogleAuthController(gateway);

    final state = await controller.handleCallback(
      Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
    );

    expect(state, GoogleConnectionState.failed);
    expect(gateway.bootstrapAccessTokens.single, 'supabase-jwt');
    expect(gateway.restoreRefreshTokens, ['supabase-refresh']);
  });

  test('callback reports signed out when callback parsing fails', () async {
    final gateway = _FakeGoogleAuthGateway()
      ..callbackException = const FormatException('Malformed callback URL');
    final controller = GoogleAuthController(gateway);

    final state = await controller.handleCallback(
      Uri.parse('http://127.0.0.1:56691/#broken'),
    );

    expect(state, GoogleConnectionState.signedOut);
    expect(gateway.bootstrapBodies, isEmpty);
  });

  test('bootstrap response parser maps edge function states', () {
    expect(
      GoogleAuthBootstrapResult.fromFunctionData({'ok': true}).status,
      GoogleAuthBootstrapStatus.ok,
    );
    expect(
      GoogleAuthBootstrapResult.fromFunctionData({
        'ok': false,
        'errorCode': 'reconnect_required',
      }).status,
      GoogleAuthBootstrapStatus.reconnectNeeded,
    );
    expect(
      GoogleAuthBootstrapResult.fromFunctionData({
        'ok': false,
        'errorCode': 'token_store_failed',
      }).status,
      GoogleAuthBootstrapStatus.failed,
    );
    expect(
      GoogleAuthBootstrapResult.fromFunctionData(null).status,
      GoogleAuthBootstrapStatus.failed,
    );
  });
}

final class _CallbackParsingProbeGateway implements GoogleAuthGateway {
  _CallbackParsingProbeGateway(this._gateway);

  final GoogleAuthGateway _gateway;
  final bootstrapBodies = <Map<String, Object?>>[];

  @override
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> launch(Uri url) {
    throw UnimplementedError();
  }

  @override
  Future<GoogleAuthSession?> sessionFromCallback(Uri uri) {
    return _gateway.sessionFromCallback(uri);
  }

  @override
  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  }) async {
    bootstrapBodies.add(body);
    return const GoogleAuthBootstrapResult.ok();
  }
}

final class _FakeGoogleAuthGateway implements GoogleAuthGateway {
  final signInRequests =
      <({String redirectTo, String scopes, Map<String, String> queryParams})>[];
  final launchedUrls = <Uri>[];
  final bootstrapAccessTokens = <String>[];
  final bootstrapBodies = <Map<String, Object?>>[];
  final restoreAccessTokens = <String>[];
  final restoreRefreshTokens = <String>[];
  GoogleAuthSession? callbackSession;
  Object? callbackException;
  Object? bootstrapException;
  Object? restoreException;
  GoogleAuthBootstrapResult bootstrapResult =
      const GoogleAuthBootstrapResult.ok();

  @override
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  }) async {
    signInRequests.add((
      redirectTo: redirectTo,
      scopes: scopes,
      queryParams: queryParams,
    ));
    return Uri.parse('https://auth.example/google');
  }

  @override
  Future<void> launch(Uri url) async {
    launchedUrls.add(url);
  }

  @override
  Future<GoogleAuthSession?> sessionFromCallback(Uri uri) async {
    final exception = callbackException;
    if (exception != null) {
      Error.throwWithStackTrace(exception, StackTrace.current);
    }
    return callbackSession;
  }

  @override
  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  }) async {
    restoreAccessTokens.add(accessToken);
    restoreRefreshTokens.add(refreshToken);
    final exception = restoreException;
    if (exception != null) {
      Error.throwWithStackTrace(exception, StackTrace.current);
    }
  }

  @override
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  }) async {
    bootstrapAccessTokens.add(supabaseAccessToken);
    bootstrapBodies.add(body);
    final exception = bootstrapException;
    if (exception != null) {
      Error.throwWithStackTrace(exception, StackTrace.current);
    }
    return bootstrapResult;
  }
}

Future<HttpServer> _serveSupabaseAuthUser() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  unawaited(() async {
    await for (final request in server) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'id': 'user-1',
          'aud': 'authenticated',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
          'created_at': '2026-06-29T00:00:00.000Z',
        }),
      );
      await request.response.close();
    }
  }());
  return server;
}

String _rawJwt(Map<String, Object?> payload) {
  String encodePart(Map<String, Object?> value) {
    return base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  }

  return '${encodePart({'alg': 'none', 'typ': 'JWT'})}.${encodePart(payload)}.';
}
