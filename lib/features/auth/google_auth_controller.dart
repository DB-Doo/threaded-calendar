import 'google_auth_gateway.dart';

enum GoogleConnectionState {
  sampleMode,
  signedOut,
  connecting,
  connected,
  reconnectNeeded,
  failed,
}

final class GoogleAuthController {
  GoogleAuthController(this._gateway);

  static const requiredScopes = <String>[
    'https://www.googleapis.com/auth/calendar.calendarlist.readonly',
    'https://www.googleapis.com/auth/calendar.events.owned',
    'https://www.googleapis.com/auth/tasks',
  ];

  final GoogleAuthGateway _gateway;

  Future<void> connect({required String redirectTo}) async {
    final url = await _gateway.googleOAuthUrl(
      redirectTo: redirectTo,
      scopes: requiredScopes.join(' '),
      queryParams: const {'access_type': 'offline', 'prompt': 'consent'},
    );
    await _gateway.launch(url);
  }

  Future<GoogleConnectionState> handleCallback(Uri uri) async {
    final GoogleAuthSession? session;
    try {
      session = await _gateway.sessionFromCallback(uri);
    } on FormatException {
      return GoogleConnectionState.signedOut;
    }
    if (session == null) {
      return GoogleConnectionState.signedOut;
    }
    final providerToken = session.providerToken;
    final providerRefreshToken = session.providerRefreshToken;
    if (providerToken == null ||
        providerToken.trim().isEmpty ||
        providerRefreshToken == null ||
        providerRefreshToken.trim().isEmpty) {
      return GoogleConnectionState.reconnectNeeded;
    }
    final GoogleAuthBootstrapResult result;
    try {
      result = await _gateway.bootstrapGoogleTokens(
        supabaseAccessToken: session.supabaseAccessToken,
        body: {
          'providerToken': providerToken,
          'providerRefreshToken': providerRefreshToken,
          'requiredScopes': requiredScopes,
        },
      );
    } catch (_) {
      return GoogleConnectionState.failed;
    }
    return switch (result.status) {
      GoogleAuthBootstrapStatus.ok => await _restoreSupabaseSession(session),
      GoogleAuthBootstrapStatus.reconnectNeeded =>
        GoogleConnectionState.reconnectNeeded,
      GoogleAuthBootstrapStatus.failed => GoogleConnectionState.failed,
    };
  }

  Future<GoogleConnectionState> _restoreSupabaseSession(
    GoogleAuthSession session,
  ) async {
    try {
      await _gateway.restoreSupabaseSession(
        accessToken: session.supabaseAccessToken,
        refreshToken: session.supabaseRefreshToken,
      );
    } catch (_) {
      return GoogleConnectionState.failed;
    }
    return GoogleConnectionState.connected;
  }
}
