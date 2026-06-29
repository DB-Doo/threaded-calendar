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
        'expiresIn': 3600,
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
}

final class _FakeGoogleAuthGateway implements GoogleAuthGateway {
  final signInRequests =
      <({String redirectTo, String scopes, Map<String, String> queryParams})>[];
  final launchedUrls = <Uri>[];
  final bootstrapBodies = <Map<String, Object?>>[];
  GoogleAuthSession? callbackSession;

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
    return callbackSession;
  }

  @override
  Future<void> bootstrapGoogleTokens(Map<String, Object?> body) async {
    bootstrapBodies.add(body);
  }
}
