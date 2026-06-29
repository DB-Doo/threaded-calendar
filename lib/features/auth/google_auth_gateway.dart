import 'package:supabase/supabase.dart';
import 'package:url_launcher/url_launcher.dart';

final class GoogleAuthSession {
  const GoogleAuthSession({
    required this.supabaseAccessToken,
    required this.supabaseRefreshToken,
    required this.providerToken,
    required this.providerRefreshToken,
    required this.expiresIn,
  });

  final String supabaseAccessToken;
  final String supabaseRefreshToken;
  final String? providerToken;
  final String? providerRefreshToken;
  final int? expiresIn;
}

enum GoogleAuthBootstrapStatus { ok, reconnectNeeded, failed }

final class GoogleAuthBootstrapResult {
  const GoogleAuthBootstrapResult.ok()
    : this._(GoogleAuthBootstrapStatus.ok, null);

  const GoogleAuthBootstrapResult.reconnectNeeded([String? message])
    : this._(GoogleAuthBootstrapStatus.reconnectNeeded, message);

  const GoogleAuthBootstrapResult.failed([String? message])
    : this._(GoogleAuthBootstrapStatus.failed, message);

  const GoogleAuthBootstrapResult._(this.status, this.message);

  factory GoogleAuthBootstrapResult.fromFunctionData(Object? data) {
    if (data is Map && data['ok'] == true) {
      return const GoogleAuthBootstrapResult.ok();
    }

    final errorCode = data is Map ? data['errorCode'] : null;
    final errorMessage = data is Map ? data['errorMessage'] : null;
    final message = errorMessage is String && errorMessage.trim().isNotEmpty
        ? errorMessage.trim()
        : null;

    if (errorCode == 'reconnect_required') {
      return GoogleAuthBootstrapResult.reconnectNeeded(message);
    }

    return GoogleAuthBootstrapResult.failed(message);
  }

  final GoogleAuthBootstrapStatus status;
  final String? message;
}

abstract interface class GoogleAuthGateway {
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  });

  Future<void> launch(Uri url);

  Future<GoogleAuthSession?> sessionFromCallback(Uri uri);

  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  });

  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  });
}

final class SupabaseGoogleAuthGateway implements GoogleAuthGateway {
  SupabaseGoogleAuthGateway(this._client);

  SupabaseGoogleAuthGateway.fromConfig({
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) : this(
         createClient(
           supabaseUrl: supabaseUrl,
           supabaseAnonKey: supabaseAnonKey,
         ),
       );

  static SupabaseClient createClient({
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) {
    return SupabaseClient(
      supabaseUrl,
      supabaseAnonKey,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
  }

  final SupabaseClient _client;

  @override
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  }) async {
    final response = await _client.auth.getOAuthSignInUrl(
      provider: OAuthProvider.google,
      redirectTo: redirectTo,
      scopes: scopes,
      queryParams: queryParams,
    );
    return Uri.parse(response.url);
  }

  @override
  Future<void> launch(Uri url) async {
    final launched = await launchUrl(
      url,
      mode: LaunchMode.platformDefault,
      webOnlyWindowName: '_self',
    );
    if (!launched) {
      throw StateError('Could not open Google sign-in URL.');
    }
  }

  @override
  Future<GoogleAuthSession?> sessionFromCallback(Uri uri) async {
    if (!uri.hasQuery && uri.fragment.isEmpty) {
      return null;
    }
    if (_hasOAuthCode(uri)) {
      return null;
    }
    try {
      final response = await _client.auth.getSessionFromUrl(
        uri,
        storeSession: false,
      );
      final session = response.session;
      final refreshToken = session.refreshToken;
      if (refreshToken == null || refreshToken.trim().isEmpty) {
        return null;
      }
      return GoogleAuthSession(
        supabaseAccessToken: session.accessToken,
        supabaseRefreshToken: refreshToken,
        providerToken: session.providerToken,
        providerRefreshToken: session.providerRefreshToken,
        expiresIn: session.expiresIn,
      );
    } on AuthException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static bool _hasOAuthCode(Uri uri) {
    if (uri.queryParameters.containsKey('code')) {
      return true;
    }
    if (uri.fragment.isEmpty) {
      return false;
    }
    try {
      return Uri.splitQueryString(uri.fragment).containsKey('code');
    } on FormatException {
      return false;
    }
  }

  @override
  Future<void> restoreSupabaseSession({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _client.auth.setSession(refreshToken, accessToken: accessToken);
  }

  @override
  Future<GoogleAuthBootstrapResult> bootstrapGoogleTokens({
    required String supabaseAccessToken,
    required Map<String, Object?> body,
  }) async {
    final response = await _client.functions.invoke(
      'google-token-bootstrap',
      headers: {'Authorization': 'Bearer $supabaseAccessToken'},
      body: body,
    );
    return GoogleAuthBootstrapResult.fromFunctionData(response.data);
  }
}
