import 'package:flutter_test/flutter_test.dart';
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

  test(
    'callback sends transient provider tokens to bootstrap function',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
          providerToken: 'google-access',
          providerRefreshToken: 'google-refresh',
          expiresIn: 3600,
        );
      final controller = GoogleAuthController(gateway);

      final state = await controller.handleCallback(
        Uri.parse('http://127.0.0.1:56691/#access_token=supabase-jwt'),
      );

      expect(state, GoogleConnectionState.connected);
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
    },
  );

  test(
    'callback reports reconnect when provider refresh token is missing',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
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
    },
  );

  test(
    'callback reports reconnect when provider token is missing or blank',
    () async {
      for (final providerToken in <String?>[null, '  ']) {
        final gateway = _FakeGoogleAuthGateway()
          ..callbackSession = GoogleAuthSession(
            supabaseAccessToken: 'supabase-jwt',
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
      }
    },
  );

  test(
    'callback reports reconnect when provider refresh token is blank',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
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
    'callback reports reconnect when bootstrap function requires reconnect',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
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
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
    },
  );

  test(
    'callback reports failed when bootstrap function rejects without reconnect',
    () async {
      final gateway = _FakeGoogleAuthGateway()
        ..callbackSession = const GoogleAuthSession(
          supabaseAccessToken: 'supabase-jwt',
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
      expect(gateway.bootstrapBodies.single, {
        'providerToken': 'google-access',
        'providerRefreshToken': 'google-refresh',
        'requiredScopes': GoogleAuthController.requiredScopes,
      });
    },
  );

  test('callback reports failed when bootstrap function throws', () async {
    final gateway = _FakeGoogleAuthGateway()
      ..callbackSession = const GoogleAuthSession(
        supabaseAccessToken: 'supabase-jwt',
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
    expect(gateway.bootstrapBodies.single, {
      'providerToken': 'google-access',
      'providerRefreshToken': 'google-refresh',
      'requiredScopes': GoogleAuthController.requiredScopes,
    });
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

final class _FakeGoogleAuthGateway implements GoogleAuthGateway {
  final signInRequests =
      <({String redirectTo, String scopes, Map<String, String> queryParams})>[];
  final launchedUrls = <Uri>[];
  final bootstrapBodies = <Map<String, Object?>>[];
  GoogleAuthSession? callbackSession;
  Object? callbackException;
  Object? bootstrapException;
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
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens(
    Map<String, Object?> body,
  ) async {
    bootstrapBodies.add(body);
    final exception = bootstrapException;
    if (exception != null) {
      Error.throwWithStackTrace(exception, StackTrace.current);
    }
    return bootstrapResult;
  }
}
