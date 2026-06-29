# Google Calendar Tasks Sync Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Google login that grants Calendar and Tasks access, imports Google Calendar events and Google Tasks, and syncs app create/edit/delete/complete actions back to the correct Google service.

**Architecture:** Keep Flutter as the UI/client shell and Supabase as the auth, persistence, and Google-token boundary. Flutter uses the core `supabase` package and `url_launcher` for OAuth redirects; all Google REST reads/writes go through Supabase Edge Functions. Calendar and Tasks share token storage but use separate sync clients and repository routing by `TimelineCardKind`.

**Tech Stack:** Flutter, Dart, Material 3, Riverpod, GoRouter, core `supabase` Dart client, `url_launcher`, Supabase Edge Functions on Deno, Google Calendar API v3, Google Tasks API v1, PostgreSQL migrations, Flutter widget/unit tests, Deno unit tests.

---

## File Structure

- Create `lib/app/app_config.dart`: reads `String.fromEnvironment` values and exposes sample vs Supabase mode.
- Create `lib/features/auth/google_auth_controller.dart`: pure Dart auth coordinator that builds the OAuth URL, handles callback sessions, and invokes token bootstrap.
- Create `lib/features/auth/google_auth_gateway.dart`: interface plus Supabase implementation around `GoTrueClient`, `SupabaseClient.functions`, and `url_launcher`.
- Create `test/features/auth/google_auth_controller_test.dart`: tests scope construction, callback bootstrap, sample mode, and reconnect errors.
- Modify `pubspec.yaml`: add `url_launcher`.
- Modify `lib/app/threaded_calendar_app.dart`: accepts app config and optional auth gateway/client factory.
- Modify `lib/features/calendar/presentation/calendar_home_screen.dart`: add auth state, connect button, refresh button, connected/reconnect UI, and repository selection.
- Modify `lib/features/calendar/data/calendar_repository.dart`: add `refreshGoogle()` and `completeCard()` contracts.
- Modify `lib/features/calendar/application/calendar_controller.dart`: expose refresh and complete actions.
- Modify `lib/features/calendar/domain/timeline_card.dart`: add Google Tasks remote identity/status fields and completion helpers.
- Modify `lib/features/calendar/data/sample_calendar_repository.dart`: keep sample mode complete/refresh behavior local.
- Modify `lib/features/calendar/data/supabase_calendar_repository.dart`: map task fields, route event/reminder writes to `calendar-sync`, route task writes to `tasks-sync`, and import remote data.
- Modify `test/features/calendar/data/supabase_calendar_repository_test.dart`: cover mapping, task routing, import, complete/reopen, and archive no-remote-delete behavior.
- Modify `test/features/calendar/application/calendar_controller_test.dart`: cover refresh and complete state reload.
- Modify `test/features/calendar/presentation/calendar_home_screen_test.dart`: cover signed-out, connected, reconnect, and manual refresh UI.
- Modify `supabase/migrations/0001_calendar_core.sql`: add token table, task columns, default imported threads metadata, and policies.
- Create `supabase/functions/_shared/auth.ts`: shared CORS, JWT subject extraction, JSON helpers.
- Create `supabase/functions/_shared/google_tokens.ts`: token-store implementation and refresh helper.
- Create `supabase/functions/google-token-bootstrap/index.ts`: stores provider tokens and validates scopes.
- Modify `supabase/functions/calendar-sync/types.ts`: include import operations and calendar event payloads.
- Modify `supabase/functions/calendar-sync/google_calendar_client.ts`: implement real Calendar REST client against `https://www.googleapis.com/calendar/v3`.
- Modify `supabase/functions/calendar-sync/index.ts`: add import operation and token-backed default HTTP client.
- Create `supabase/functions/tasks-sync/types.ts`: task sync request/response types.
- Create `supabase/functions/tasks-sync/google_tasks_client.ts`: implement real Tasks REST client against `https://tasks.googleapis.com/tasks/v1`.
- Create `supabase/functions/tasks-sync/index.ts`: import/create/update/complete/delete Tasks operations.
- Add `supabase/functions/tasks-sync/index_test.ts`, `supabase/functions/google-token-bootstrap/index_test.ts`, and expand `supabase/functions/calendar-sync/index_test.ts`.
- Modify `supabase/config.toml`: enable `google-token-bootstrap` and `tasks-sync` with JWT verification.
- Modify `docs/setup/google-calendar.md` and `docs/setup/supabase.md`: exact setup and local run commands.

## Task 1: App Config And Google Auth Boundary

**Files:**
- Create: `lib/app/app_config.dart`
- Create: `lib/features/auth/google_auth_controller.dart`
- Create: `lib/features/auth/google_auth_gateway.dart`
- Create: `test/features/auth/google_auth_controller_test.dart`
- Modify: `pubspec.yaml`

- [ ] **Step 1: Add dependency**

Modify `pubspec.yaml` dependencies:

```yaml
dependencies:
  flutter:
    sdk: flutter

  cupertino_icons: ^1.0.8
  flutter_riverpod: ^3.3.2
  go_router: ^17.3.0
  intl: ^0.20.3
  uuid: ^4.5.3
  supabase: ^2.13.0
  url_launcher: ^6.3.2
```

Run: `flutter pub get`

Expected: dependency resolution succeeds and `pubspec.lock` updates.

- [ ] **Step 2: Write failing auth controller tests**

Create `test/features/auth/google_auth_controller_test.dart`:

```dart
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

  test('connect requests exact Google scopes and offline refresh access', () async {
    final gateway = _FakeGoogleAuthGateway();
    final controller = GoogleAuthController(gateway);

    await controller.connect(redirectTo: 'http://127.0.0.1:56691/');

    expect(gateway.signInRequests.single, (
      redirectTo: 'http://127.0.0.1:56691/',
      scopes:
          'https://www.googleapis.com/auth/calendar.calendarlist.readonly '
          'https://www.googleapis.com/auth/calendar.events.owned '
          'https://www.googleapis.com/auth/tasks',
      queryParams: {'access_type': 'offline', 'prompt': 'consent'},
    ));
    expect(gateway.launchedUrls.single, Uri.parse('https://auth.example/google'));
  });

  test('callback sends transient provider tokens to bootstrap function', () async {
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
  });

  test('callback reports reconnect when provider refresh token is missing', () async {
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
  });
}

final class _FakeGoogleAuthGateway implements GoogleAuthGateway {
  final signInRequests = <({
    String redirectTo,
    String scopes,
    Map<String, String> queryParams,
  })>[];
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
```

- [ ] **Step 3: Run auth tests to verify they fail**

Run: `flutter test test/features/auth/google_auth_controller_test.dart`

Expected: FAIL because `AppConfig`, `GoogleAuthController`, and `GoogleAuthGateway` do not exist.

- [ ] **Step 4: Implement app config**

Create `lib/app/app_config.dart`:

```dart
final class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  factory AppConfig.fromEnvironment() {
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  String get modeLabel => isSupabaseConfigured ? 'Google sync' : 'Sample mode';
}
```

- [ ] **Step 5: Implement auth gateway contract and Supabase gateway**

Create `lib/features/auth/google_auth_gateway.dart`:

```dart
import 'package:supabase/supabase.dart';
import 'package:url_launcher/url_launcher.dart';

final class GoogleAuthSession {
  const GoogleAuthSession({
    required this.supabaseAccessToken,
    required this.providerToken,
    required this.providerRefreshToken,
    required this.expiresIn,
  });

  final String supabaseAccessToken;
  final String? providerToken;
  final String? providerRefreshToken;
  final int? expiresIn;
}

abstract interface class GoogleAuthGateway {
  Future<Uri> googleOAuthUrl({
    required String redirectTo,
    required String scopes,
    required Map<String, String> queryParams,
  });

  Future<void> launch(Uri url);

  Future<GoogleAuthSession?> sessionFromCallback(Uri uri);

  Future<void> bootstrapGoogleTokens(Map<String, Object?> body);
}

final class SupabaseGoogleAuthGateway implements GoogleAuthGateway {
  SupabaseGoogleAuthGateway(this._client);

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
    final response = await _client.auth.getSessionFromUrl(uri);
    final session = response.session;
    return GoogleAuthSession(
      supabaseAccessToken: session.accessToken,
      providerToken: session.providerToken,
      providerRefreshToken: session.providerRefreshToken,
      expiresIn: session.expiresIn,
    );
  }

  @override
  Future<void> bootstrapGoogleTokens(Map<String, Object?> body) async {
    await _client.functions.invoke('google-token-bootstrap', body: body);
  }
}
```

- [ ] **Step 6: Implement auth controller**

Create `lib/features/auth/google_auth_controller.dart`:

```dart
import 'google_auth_gateway.dart';

enum GoogleConnectionState {
  sampleMode,
  signedOut,
  connecting,
  connected,
  reconnectNeeded,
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
    final session = await _gateway.sessionFromCallback(uri);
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
    await _gateway.bootstrapGoogleTokens({
      'providerToken': providerToken,
      'providerRefreshToken': providerRefreshToken,
      'expiresIn': session.expiresIn,
      'requiredScopes': requiredScopes,
    });
    return GoogleConnectionState.connected;
  }
}
```

- [ ] **Step 7: Verify auth tests pass**

Run: `flutter test test/features/auth/google_auth_controller_test.dart`

Expected: PASS.

- [ ] **Step 8: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/app/app_config.dart lib/features/auth/google_auth_controller.dart lib/features/auth/google_auth_gateway.dart test/features/auth/google_auth_controller_test.dart
git commit -m "feat: add google auth boundary"
```

## Task 2: Token Storage And Bootstrap Edge Function

**Files:**
- Modify: `supabase/migrations/0001_calendar_core.sql`
- Create: `supabase/functions/_shared/auth.ts`
- Create: `supabase/functions/_shared/google_tokens.ts`
- Create: `supabase/functions/google-token-bootstrap/index.ts`
- Create: `supabase/functions/google-token-bootstrap/index_test.ts`
- Modify: `supabase/config.toml`

- [ ] **Step 1: Write failing token bootstrap tests**

Create `supabase/functions/google-token-bootstrap/index_test.ts`:

```ts
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleTokenBootstrap } from "./index.ts";
import type { GoogleTokenStore } from "../_shared/google_tokens.ts";

const requiredScopes = [
  "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
  "https://www.googleapis.com/auth/calendar.events.owned",
  "https://www.googleapis.com/auth/tasks",
];

Deno.test("stores transient provider tokens for authenticated user", async () => {
  const saved: unknown[] = [];
  const store: GoogleTokenStore = {
    save: async (tokenSet) => saved.push(tokenSet),
    load: async () => null,
  };

  const response = await handleTokenBootstrap(
    {
      providerToken: "google-access",
      providerRefreshToken: "google-refresh",
      expiresIn: 3600,
      requiredScopes,
    },
    { userId: "user-1" },
    store,
    () => 1000,
  );

  assertEquals(response, { ok: true });
  assertEquals(saved, [{
    userId: "user-1",
    accessToken: "google-access",
    refreshToken: "google-refresh",
    expiresAt: 4600,
    scopes: requiredScopes,
  }]);
});

Deno.test("rejects missing refresh token", async () => {
  const store: GoogleTokenStore = {
    save: async () => {
      throw new Error("should not save");
    },
    load: async () => null,
  };

  const response = await handleTokenBootstrap(
    {
      providerToken: "google-access",
      providerRefreshToken: "",
      requiredScopes,
    },
    { userId: "user-1" },
    store,
  );

  assertEquals(response, {
    ok: false,
    errorCode: "reconnect_required",
    errorMessage: "Google refresh token is required",
  });
});
```

- [ ] **Step 2: Run bootstrap test to verify it fails**

Run: `deno test --allow-env --allow-net supabase/functions/google-token-bootstrap/index_test.ts`

Expected: FAIL because files do not exist.

- [ ] **Step 3: Extend migration**

Append to `supabase/migrations/0001_calendar_core.sql` before policies if applying fresh, or create a follow-up migration if the database has already been applied:

```sql
create table public.google_oauth_tokens (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  access_token text,
  refresh_token text not null,
  expires_at timestamptz,
  scopes text[] not null default '{}',
  updated_at timestamptz not null default now()
);

alter table public.google_oauth_tokens enable row level security;

create policy "google_oauth_tokens_no_client_access"
on public.google_oauth_tokens for all
using (false)
with check (false);
```

- [ ] **Step 4: Add shared auth helpers**

Create `supabase/functions/_shared/auth.ts`:

```ts
export type SupabaseUserContext = {
  userId: string;
};

export const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, x-client-info, apikey, content-type",
  "access-control-allow-methods": "POST, OPTIONS",
};

export function contextFromAuthorization(
  authorization: string | null,
): SupabaseUserContext | null {
  if (authorization == null || !authorization.startsWith("Bearer ")) {
    return null;
  }
  const token = authorization.substring("Bearer ".length);
  const parts = token.split(".");
  if (parts.length !== 3) {
    return null;
  }
  try {
    const payload = JSON.parse(base64UrlDecode(parts[1])) as { sub?: unknown };
    return typeof payload.sub === "string" && payload.sub.trim().length > 0
      ? { userId: payload.sub.trim() }
      : null;
  } catch (_) {
    return null;
  }
}

export function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return Response.json(body, {
    ...init,
    headers: { ...corsHeaders, ...init.headers },
  });
}

function base64UrlDecode(value: string): string {
  const padded = value.padEnd(value.length + (4 - value.length % 4) % 4, "=");
  return atob(padded.replaceAll("-", "+").replaceAll("_", "/"));
}
```

- [ ] **Step 5: Add shared token store**

Create `supabase/functions/_shared/google_tokens.ts`:

```ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

export type GoogleStoredTokenSet = {
  userId: string;
  accessToken: string | null;
  refreshToken: string;
  expiresAt: number | null;
  scopes: string[];
};

export type GoogleTokenStore = {
  load(userId: string): Promise<GoogleStoredTokenSet | null>;
  save(tokenSet: GoogleStoredTokenSet): Promise<void>;
};

export function supabaseGoogleTokenStore(): GoogleTokenStore {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    throw new Error("Supabase token store secrets are missing");
  }
  const client = createClient(supabaseUrl, serviceRoleKey);
  return {
    async load(userId) {
      const { data, error } = await client
        .from("google_oauth_tokens")
        .select()
        .eq("owner_id", userId)
        .maybeSingle();
      if (error) throw error;
      if (data == null) return null;
      return {
        userId,
        accessToken: data.access_token,
        refreshToken: data.refresh_token,
        expiresAt: data.expires_at == null
          ? null
          : Math.floor(Date.parse(data.expires_at) / 1000),
        scopes: data.scopes ?? [],
      };
    },
    async save(tokenSet) {
      const expiresAt = tokenSet.expiresAt == null
        ? null
        : new Date(tokenSet.expiresAt * 1000).toISOString();
      const { error } = await client.from("google_oauth_tokens").upsert({
        owner_id: tokenSet.userId,
        access_token: tokenSet.accessToken,
        refresh_token: tokenSet.refreshToken,
        expires_at: expiresAt,
        scopes: tokenSet.scopes,
        updated_at: new Date().toISOString(),
      });
      if (error) throw error;
    },
  };
}
```

- [ ] **Step 6: Add bootstrap function**

Create `supabase/functions/google-token-bootstrap/index.ts`:

```ts
import {
  contextFromAuthorization,
  corsHeaders,
  jsonResponse,
  type SupabaseUserContext,
} from "../_shared/auth.ts";
import {
  supabaseGoogleTokenStore,
  type GoogleTokenStore,
} from "../_shared/google_tokens.ts";

export type TokenBootstrapRequest = {
  providerToken?: unknown;
  providerRefreshToken?: unknown;
  expiresIn?: unknown;
  requiredScopes?: unknown;
};

export type TokenBootstrapResponse = {
  ok: boolean;
  errorCode?: string;
  errorMessage?: string;
};

export async function handleTokenBootstrap(
  request: TokenBootstrapRequest,
  context: SupabaseUserContext,
  store: GoogleTokenStore,
  nowSeconds: () => number = () => Math.floor(Date.now() / 1000),
): Promise<TokenBootstrapResponse> {
  if (typeof request.providerToken !== "string" || !request.providerToken.trim()) {
    return {
      ok: false,
      errorCode: "reconnect_required",
      errorMessage: "Google access token is required",
    };
  }
  if (
    typeof request.providerRefreshToken !== "string" ||
    !request.providerRefreshToken.trim()
  ) {
    return {
      ok: false,
      errorCode: "reconnect_required",
      errorMessage: "Google refresh token is required",
    };
  }
  const requiredScopes = Array.isArray(request.requiredScopes)
    ? request.requiredScopes.filter((scope): scope is string =>
      typeof scope === "string" && scope.trim().length > 0
    )
    : [];

  await store.save({
    userId: context.userId,
    accessToken: request.providerToken.trim(),
    refreshToken: request.providerRefreshToken.trim(),
    expiresAt: typeof request.expiresIn === "number"
      ? nowSeconds() + request.expiresIn
      : null,
    scopes: requiredScopes,
  });
  return { ok: true };
}

export async function handleHttpRequest(request: Request): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ ok: false, errorMessage: "POST required" }, {
      status: 405,
    });
  }
  const context = contextFromAuthorization(request.headers.get("authorization"));
  if (context == null) {
    return jsonResponse(
      { ok: false, errorMessage: "Authenticated user is required" },
      { status: 401 },
    );
  }
  const body = await request.json() as TokenBootstrapRequest;
  return jsonResponse(
    await handleTokenBootstrap(body, context, supabaseGoogleTokenStore()),
  );
}

if (import.meta.main) {
  Deno.serve((request) => handleHttpRequest(request));
}
```

- [ ] **Step 7: Register functions**

Modify `supabase/config.toml`:

```toml
[functions.calendar-sync]
verify_jwt = true

[functions.google-token-bootstrap]
verify_jwt = true

[functions.tasks-sync]
verify_jwt = true
```

- [ ] **Step 8: Verify bootstrap tests pass**

Run: `deno test --allow-env --allow-net supabase/functions/google-token-bootstrap/index_test.ts`

Expected: PASS.

- [ ] **Step 9: Commit**

```bash
git add supabase/migrations/0001_calendar_core.sql supabase/config.toml supabase/functions/_shared supabase/functions/google-token-bootstrap
git commit -m "feat: store google oauth tokens"
```

## Task 3: Domain And Schema For Google Tasks

**Files:**
- Modify: `lib/features/calendar/domain/timeline_card.dart`
- Modify: `lib/features/calendar/data/supabase_calendar_repository.dart`
- Modify: `lib/features/calendar/data/sample_calendar_repository.dart`
- Modify: `supabase/migrations/0001_calendar_core.sql`
- Modify: `test/features/calendar/domain/calendar_models_test.dart`
- Modify: `test/features/calendar/data/supabase_calendar_repository_test.dart`

- [ ] **Step 1: Write failing model and mapper tests**

Add to `test/features/calendar/domain/calendar_models_test.dart`:

```dart
test('task card exposes Google task identity and completion state', () {
  final card = TimelineCard(
    id: 'task-1',
    threadId: 'thread-1',
    title: 'Pay bill',
    kind: TimelineCardKind.task,
    start: DateTime.utc(2026, 5, 22, 9),
    end: DateTime.utc(2026, 5, 22, 10),
    syncStatus: const SyncStatus.synced(),
    googleTaskListId: '@default',
    googleTaskId: 'google-task-1',
    googleTaskStatus: GoogleTaskStatus.needsAction,
  );

  expect(card.isGoogleBacked, isTrue);
  expect(card.isCompletedTask, isFalse);

  final completed = card.completedTask(DateTime.utc(2026, 5, 22, 15));

  expect(completed.googleTaskStatus, GoogleTaskStatus.completed);
  expect(completed.googleTaskCompletedAt, DateTime.utc(2026, 5, 22, 15));
  expect(completed.isCompletedTask, isTrue);
});
```

Add to `test/features/calendar/data/supabase_calendar_repository_test.dart`:

```dart
test('card row maps Google Tasks metadata', () {
  final card = SupabaseCalendarMapper.cardFromRow({
    'id': 'task-1',
    'thread_id': 'thread-1',
    'title': 'Pay bill',
    'notes': 'Before Friday',
    'kind': 'task',
    'starts_at': '2026-05-22T09:00:00.000Z',
    'ends_at': '2026-05-22T10:00:00.000Z',
    'sync_status': 'synced',
    'google_calendar_id': null,
    'google_event_id': null,
    'google_task_list_id': '@default',
    'google_task_id': 'task-google-1',
    'google_task_status': 'completed',
    'google_task_completed_at': '2026-05-22T15:00:00.000Z',
  });

  expect(card.googleTaskListId, '@default');
  expect(card.googleTaskId, 'task-google-1');
  expect(card.googleTaskStatus, GoogleTaskStatus.completed);
  expect(card.googleTaskCompletedAt, DateTime.utc(2026, 5, 22, 15));
});

test('card maps Google Tasks metadata to row', () {
  final row = SupabaseCalendarMapper.cardToRow(
    TimelineCard(
      id: 'task-1',
      threadId: 'thread-1',
      title: 'Pay bill',
      kind: TimelineCardKind.task,
      start: DateTime.utc(2026, 5, 22, 9),
      end: DateTime.utc(2026, 5, 22, 10),
      syncStatus: const SyncStatus.synced(),
      googleTaskListId: '@default',
      googleTaskId: 'task-google-1',
      googleTaskStatus: GoogleTaskStatus.completed,
      googleTaskCompletedAt: DateTime.utc(2026, 5, 22, 15),
    ),
    'owner-1',
  );

  expect(row['google_task_list_id'], '@default');
  expect(row['google_task_id'], 'task-google-1');
  expect(row['google_task_status'], 'completed');
  expect(row['google_task_completed_at'], '2026-05-22T15:00:00.000Z');
});
```

- [ ] **Step 2: Run model/mapper tests to verify they fail**

Run: `flutter test test/features/calendar/domain/calendar_models_test.dart test/features/calendar/data/supabase_calendar_repository_test.dart`

Expected: FAIL because task fields and enum do not exist.

- [ ] **Step 3: Add task fields to domain model**

Modify `lib/features/calendar/domain/timeline_card.dart`:

```dart
enum TimelineCardKind { event, task, reminder }

enum GoogleTaskStatus {
  needsAction,
  completed;

  static GoogleTaskStatus? fromName(String? value) {
    return switch (value) {
      'needsAction' => GoogleTaskStatus.needsAction,
      'completed' => GoogleTaskStatus.completed,
      null => null,
      _ => throw FormatException('Unknown google_task_status value: $value'),
    };
  }
}
```

Add constructor fields:

```dart
this.googleTaskListId,
this.googleTaskId,
this.googleTaskStatus,
this.googleTaskCompletedAt,
```

Add properties:

```dart
final String? googleTaskListId;
final String? googleTaskId;
final GoogleTaskStatus? googleTaskStatus;
final DateTime? googleTaskCompletedAt;

bool get isGoogleTaskBacked => googleTaskId != null;
bool get isCompletedTask => googleTaskStatus == GoogleTaskStatus.completed;
```

Change `isGoogleBacked`:

```dart
bool get isGoogleBacked => googleEventId != null || googleTaskId != null;
```

Add copyWith args and assignment:

```dart
Object? googleTaskListId = _unset,
Object? googleTaskId = _unset,
Object? googleTaskStatus = _unset,
Object? googleTaskCompletedAt = _unset,
```

```dart
googleTaskListId: identical(googleTaskListId, _unset)
    ? this.googleTaskListId
    : googleTaskListId as String?,
googleTaskId: identical(googleTaskId, _unset)
    ? this.googleTaskId
    : googleTaskId as String?,
googleTaskStatus: identical(googleTaskStatus, _unset)
    ? this.googleTaskStatus
    : googleTaskStatus as GoogleTaskStatus?,
googleTaskCompletedAt: identical(googleTaskCompletedAt, _unset)
    ? this.googleTaskCompletedAt
    : googleTaskCompletedAt as DateTime?,
```

Add helper methods:

```dart
TimelineCard completedTask(DateTime completedAt) {
  return copyWith(
    googleTaskStatus: GoogleTaskStatus.completed,
    googleTaskCompletedAt: completedAt.toUtc(),
  );
}

TimelineCard reopenedTask() {
  return copyWith(
    googleTaskStatus: GoogleTaskStatus.needsAction,
    googleTaskCompletedAt: null,
  );
}
```

- [ ] **Step 4: Add task columns to migration**

Modify `supabase/migrations/0001_calendar_core.sql` `timeline_cards` table:

```sql
  google_task_list_id text,
  google_task_id text,
  google_task_status text check (google_task_status in ('needsAction', 'completed')),
  google_task_completed_at timestamptz,
```

Add unique index:

```sql
create unique index timeline_cards_google_task_unique_idx
on public.timeline_cards (owner_id, google_task_list_id, google_task_id)
where google_task_id is not null;
```

- [ ] **Step 5: Map task fields**

Modify `SupabaseCalendarMapper.cardFromRow`:

```dart
googleTaskListId: row['google_task_list_id'] as String?,
googleTaskId: row['google_task_id'] as String?,
googleTaskStatus: GoogleTaskStatus.fromName(
  row['google_task_status'] as String?,
),
googleTaskCompletedAt: _dateTimeOrNull(row['google_task_completed_at']),
```

Modify `cardToRow`:

```dart
'google_task_list_id': card.googleTaskListId,
'google_task_id': card.googleTaskId,
'google_task_status': card.googleTaskStatus?.name,
'google_task_completed_at': _dateTimeToRow(card.googleTaskCompletedAt),
```

- [ ] **Step 6: Verify model and mapper tests pass**

Run: `flutter test test/features/calendar/domain/calendar_models_test.dart test/features/calendar/data/supabase_calendar_repository_test.dart`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add lib/features/calendar/domain/timeline_card.dart lib/features/calendar/data/supabase_calendar_repository.dart supabase/migrations/0001_calendar_core.sql test/features/calendar/domain/calendar_models_test.dart test/features/calendar/data/supabase_calendar_repository_test.dart
git commit -m "feat: persist google task metadata"
```

## Task 4: Calendar Sync Real Client And Import Contract

**Files:**
- Modify: `supabase/functions/calendar-sync/types.ts`
- Modify: `supabase/functions/calendar-sync/google_calendar_client.ts`
- Modify: `supabase/functions/calendar-sync/index.ts`
- Modify: `supabase/functions/calendar-sync/index_test.ts`
- Create: `supabase/functions/calendar-sync/google_calendar_client_test.ts`

- [ ] **Step 1: Add failing Calendar import tests**

Add to `supabase/functions/calendar-sync/index_test.ts`:

```ts
Deno.test("import returns Google Calendar events for date range", async () => {
  const response = await handleCalendarSync(
    {
      operation: "import",
      startsAt: "2026-05-18T00:00:00.000Z",
      endsAt: "2026-05-25T00:00:00.000Z",
    },
    {
      createEvent: async () => ({ id: "unused", updated: "unused" }),
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async (_request, context) => ({
        events: [{
          googleCalendarId: "primary",
          googleEventId: "event-1",
          title: "Dentist",
          notes: "Bring insurance card",
          startsAt: "2026-05-20T15:00:00.000Z",
          endsAt: "2026-05-20T16:00:00.000Z",
          updated: "2026-05-19T12:00:00.000Z",
        }],
        syncToken: "next-sync-token",
        contextUserId: context.userId,
      }),
    },
    syncContext,
  );

  assertEquals(response, {
    ok: true,
    events: [{
      googleCalendarId: "primary",
      googleEventId: "event-1",
      title: "Dentist",
      notes: "Bring insurance card",
      startsAt: "2026-05-20T15:00:00.000Z",
      endsAt: "2026-05-20T16:00:00.000Z",
      updated: "2026-05-19T12:00:00.000Z",
    }],
    syncToken: "next-sync-token",
    contextUserId: "user-1",
  });
});
```

Because this task extends the `GoogleCalendarClient` interface, add this method to every existing fake `GoogleCalendarClient` object in `supabase/functions/calendar-sync/index_test.ts`, including `recordingGoogleClient` and the inline fakes in create/update/delete tests:

```ts
importEvents: async () => ({ events: [] }),
```

- [ ] **Step 2: Run Calendar sync tests to verify failure**

Run: `deno test --allow-env --allow-net supabase/functions/calendar-sync/index_test.ts`

Expected: FAIL because `importEvents` contract is missing.

- [ ] **Step 3: Add failing REST client owned-calendar test**

Create `supabase/functions/calendar-sync/google_calendar_client_test.ts`:

```ts
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { GoogleCalendarRestClient } from "./google_calendar_client.ts";

Deno.test("importEvents lists owned calendars and preserves source calendar ids", async () => {
  const requestedUrls: string[] = [];
  const client = new GoogleCalendarRestClient(
    { accessTokenFor: async () => "token-1" },
    async (input) => {
      const url = String(input);
      requestedUrls.push(url);
      if (url.endsWith("/users/me/calendarList")) {
        return Response.json({
          items: [
            { id: "primary", accessRole: "owner" },
            { id: "shared-readonly", accessRole: "reader" },
            { id: "work-owned", accessRole: "owner" },
          ],
        });
      }
      if (url.includes("/calendars/primary/events")) {
        return Response.json({
          items: [{
            id: "event-1",
            summary: "Dentist",
            start: { dateTime: "2026-05-20T15:00:00.000Z" },
            end: { dateTime: "2026-05-20T16:00:00.000Z" },
          }],
        });
      }
      if (url.includes("/calendars/work-owned/events")) {
        return Response.json({
          items: [{
            id: "event-2",
            summary: "Factory call",
            start: { dateTime: "2026-05-21T15:00:00.000Z" },
            end: { dateTime: "2026-05-21T16:00:00.000Z" },
          }],
          nextSyncToken: "sync-work-owned",
        });
      }
      throw new Error(`unexpected url ${url}`);
    },
  );

  const result = await client.importEvents(
    {
      operation: "import",
      startsAt: "2026-05-18T00:00:00.000Z",
      endsAt: "2026-05-25T00:00:00.000Z",
    },
    { userId: "user-1" },
  );

  assertEquals(result.events.map((event) => event.googleCalendarId), [
    "primary",
    "work-owned",
  ]);
  assertEquals(result.events.map((event) => event.googleEventId), [
    "event-1",
    "event-2",
  ]);
  assertEquals(
    requestedUrls.some((url) => url.includes("shared-readonly/events")),
    false,
  );
});
```

- [ ] **Step 4: Run Calendar REST client test to verify failure**

Run: `deno test --allow-env --allow-net supabase/functions/calendar-sync/google_calendar_client_test.ts`

Expected: FAIL because `GoogleCalendarRestClient` and owned-calendar import are not implemented.

- [ ] **Step 5: Extend types**

Modify `supabase/functions/calendar-sync/types.ts`:

```ts
export type CalendarOperation = "create" | "update" | "delete" | "import";

export type CalendarImportRequest = {
  operation: "import";
  startsAt: string;
  endsAt: string;
  syncToken?: string;
};

export type CalendarSyncRequest =
  | { operation: Exclude<CalendarOperation, "import">; card: CalendarSyncCard }
  | CalendarImportRequest;

export type CalendarImportedEvent = {
  googleCalendarId: string;
  googleEventId: string;
  title: string;
  notes?: string;
  startsAt: string;
  endsAt: string;
  updated?: string;
};

export type CalendarSyncResponse = {
  ok: boolean;
  googleEventId?: string;
  updated?: string;
  events?: CalendarImportedEvent[];
  syncToken?: string;
  contextUserId?: string;
  errorMessage?: string;
};
```

Modify `GoogleCalendarClient`:

```ts
import type {
  CalendarImportRequest,
  CalendarImportedEvent,
  CalendarSyncCard,
  CalendarSyncContext,
} from "./types.ts";

export type GoogleCalendarImportResult = {
  events: CalendarImportedEvent[];
  syncToken?: string;
  contextUserId?: string;
};

export type GoogleCalendarClient = {
  createEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult>;
  updateEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarWriteResult>;
  deleteEvent(
    card: CalendarSyncCard,
    context: CalendarSyncContext,
  ): Promise<void>;
  importEvents(
    request: CalendarImportRequest,
    context: CalendarSyncContext,
  ): Promise<GoogleCalendarImportResult>;
};
```

- [ ] **Step 6: Implement import handling in `index.ts`**

Add switch branch:

```ts
case "import": {
  if (Number.isNaN(Date.parse(request.startsAt))) {
    return { ok: false, errorMessage: "startsAt must be a valid timestamp" };
  }
  if (Number.isNaN(Date.parse(request.endsAt))) {
    return { ok: false, errorMessage: "endsAt must be a valid timestamp" };
  }
  const result = await google.importEvents(request, context);
  return {
    ok: true,
    events: result.events,
    syncToken: result.syncToken,
    contextUserId: result.contextUserId,
  };
}
```

Add missing default client method:

```ts
importEvents: () => missingGoogleBinding(),
```

- [ ] **Step 7: Implement REST client in `google_calendar_client.ts`**

Add a class that accepts an access token provider:

```ts
export type AccessTokenProvider = {
  accessTokenFor(userId: string): Promise<string>;
};

type Fetcher = typeof fetch;

type GoogleCalendarListEntry = {
  id: string;
  accessRole: string;
};

export class GoogleCalendarRestClient implements GoogleCalendarClient {
  constructor(
    private readonly tokens: AccessTokenProvider,
    private readonly fetchImpl: Fetcher = fetch,
  ) {}

  async createEvent(card: CalendarSyncCard, context: CalendarSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await this.fetchImpl(
      `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(card.googleCalendarId)}/events`,
      {
        method: "POST",
        headers: {
          authorization: `Bearer ${accessToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify(eventBody(card)),
      },
    );
    return eventWriteResult(await parseGoogleJson(response));
  }

  async updateEvent(card: CalendarSyncCard, context: CalendarSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await this.fetchImpl(
      `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(card.googleCalendarId)}/events/${encodeURIComponent(card.googleEventId!)}`,
      {
        method: "PATCH",
        headers: {
          authorization: `Bearer ${accessToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify(eventBody(card)),
      },
    );
    return eventWriteResult(await parseGoogleJson(response));
  }

  async deleteEvent(card: CalendarSyncCard, context: CalendarSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await this.fetchImpl(
      `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(card.googleCalendarId)}/events/${encodeURIComponent(card.googleEventId!)}`,
      { method: "DELETE", headers: { authorization: `Bearer ${accessToken}` } },
    );
    if (!response.ok && response.status !== 410 && response.status !== 404) {
      throw new Error(await response.text());
    }
  }

  async importEvents(request: CalendarImportRequest, context: CalendarSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const calendars = await this.ownedCalendars(accessToken);
    const events: CalendarImportedEvent[] = [];
    let syncToken: string | undefined;
    for (const calendar of calendars) {
      const url = new URL(
        `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(calendar.id)}/events`,
      );
      url.searchParams.set("singleEvents", "true");
      url.searchParams.set("timeMin", request.startsAt);
      url.searchParams.set("timeMax", request.endsAt);
      if (request.syncToken && calendars.length === 1) {
        url.searchParams.set("syncToken", request.syncToken);
      }
      const response = await this.fetchImpl(url, {
        headers: { authorization: `Bearer ${accessToken}` },
      });
      const json = await parseGoogleJson(response);
      events.push(
        ...((json.items ?? []) as Record<string, unknown>[]).map((item) =>
          calendarEventFromJson(calendar.id, item)
        ),
      );
      if (typeof json.nextSyncToken === "string") {
        syncToken = json.nextSyncToken;
      }
    }
    return {
      events,
      syncToken,
    };
  }

  private async ownedCalendars(accessToken: string): Promise<GoogleCalendarListEntry[]> {
    const response = await this.fetchImpl(
      "https://www.googleapis.com/calendar/v3/users/me/calendarList",
      { headers: { authorization: `Bearer ${accessToken}` } },
    );
    const json = await parseGoogleJson(response);
    return ((json.items ?? []) as Record<string, unknown>[])
      .map((item) => ({
        id: typeof item.id === "string" ? item.id : "",
        accessRole: typeof item.accessRole === "string" ? item.accessRole : "",
      }))
      .filter((item) => item.id.trim().length > 0 && item.accessRole === "owner");
  }
}
```

Use helper bodies:

```ts
function eventBody(card: CalendarSyncCard) {
  return {
    summary: card.title,
    description: card.notes,
    start: { dateTime: card.startsAt },
    end: { dateTime: card.endsAt },
  };
}

async function parseGoogleJson(response: Response): Promise<Record<string, unknown>> {
  if (!response.ok) {
    throw new Error(await response.text());
  }
  if (response.status === 204) {
    return {};
  }
  return await response.json() as Record<string, unknown>;
}

function eventWriteResult(json: Record<string, unknown>): GoogleCalendarWriteResult {
  const id = json.id;
  if (typeof id !== "string" || id.trim().length === 0) {
    throw new Error("Google Calendar response missing event id");
  }
  return {
    id,
    updated: typeof json.updated === "string" ? json.updated : "",
  };
}

function calendarEventFromJson(
  googleCalendarId: string,
  json: Record<string, unknown>,
): CalendarImportedEvent {
  const start = json.start as { dateTime?: string; date?: string } | undefined;
  const end = json.end as { dateTime?: string; date?: string } | undefined;
  return {
    googleCalendarId,
    googleEventId: String(json.id),
    title: typeof json.summary === "string" ? json.summary : "Untitled event",
    notes: typeof json.description === "string" ? json.description : undefined,
    startsAt: start?.dateTime ?? `${start?.date}T00:00:00.000Z`,
    endsAt: end?.dateTime ?? `${end?.date}T23:59:59.000Z`,
    updated: typeof json.updated === "string" ? json.updated : undefined,
  };
}
```

- [ ] **Step 8: Verify Calendar function tests pass**

Run: `deno test --allow-env --allow-net supabase/functions/calendar-sync/index_test.ts supabase/functions/calendar-sync/google_calendar_client_test.ts`

Expected: PASS.

- [ ] **Step 9: Commit**

```bash
git add supabase/functions/calendar-sync
git commit -m "feat: add calendar import sync contract"
```

## Task 5: Tasks Sync Edge Function

**Files:**
- Create: `supabase/functions/tasks-sync/types.ts`
- Create: `supabase/functions/tasks-sync/google_tasks_client.ts`
- Create: `supabase/functions/tasks-sync/index.ts`
- Create: `supabase/functions/tasks-sync/index_test.ts`

- [ ] **Step 1: Write failing Tasks sync tests**

Create `supabase/functions/tasks-sync/index_test.ts`:

```ts
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleTasksSync } from "./index.ts";
import type { GoogleTasksClient } from "./google_tasks_client.ts";
import type { TasksSyncContext, TasksSyncTask } from "./types.ts";

const context: TasksSyncContext = { userId: "user-1" };
const task: TasksSyncTask = {
  id: "card-1",
  title: "Pay bill",
  notes: "Before Friday",
  dueDate: "2026-05-22",
  googleTaskListId: "@default",
};

function client(calls: string[]): GoogleTasksClient {
  return {
    importTasks: async () => ({
      tasks: [{
        googleTaskListId: "@default",
        googleTaskId: "task-1",
        title: "Pay bill",
        notes: "Before Friday",
        dueDate: "2026-05-22",
        status: "needsAction",
      }],
    }),
    createTask: async () => {
      calls.push("create");
      return { id: "task-created", updated: "2026-05-22T10:00:00.000Z" };
    },
    updateTask: async () => {
      calls.push("update");
      return { id: "task-existing", updated: "2026-05-22T11:00:00.000Z" };
    },
    deleteTask: async () => {
      calls.push("delete");
    },
  };
}

Deno.test("imports Google Tasks", async () => {
  const response = await handleTasksSync(
    { operation: "import", dueMin: "2026-05-18", dueMax: "2026-05-25" },
    client([]),
    context,
  );

  assertEquals(response.ok, true);
  assertEquals(response.tasks?.[0].googleTaskId, "task-1");
});

Deno.test("creates task and returns task id", async () => {
  const calls: string[] = [];
  const response = await handleTasksSync(
    { operation: "create", task },
    client(calls),
    context,
  );

  assertEquals(calls, ["create"]);
  assertEquals(response, {
    ok: true,
    googleTaskId: "task-created",
    updated: "2026-05-22T10:00:00.000Z",
  });
});

Deno.test("delete requires google task id", async () => {
  const response = await handleTasksSync(
    { operation: "delete", task },
    client([]),
    context,
  );

  assertEquals(response, {
    ok: false,
    errorMessage: "googleTaskId is required for delete",
  });
});
```

- [ ] **Step 2: Run Tasks sync tests to verify failure**

Run: `deno test --allow-env --allow-net supabase/functions/tasks-sync/index_test.ts`

Expected: FAIL because the function does not exist.

- [ ] **Step 3: Create Tasks types**

Create `supabase/functions/tasks-sync/types.ts`:

```ts
export type TasksOperation = "import" | "create" | "update" | "complete" | "delete";

export type TasksSyncContext = {
  userId: string;
};

export type TasksSyncTask = {
  id: string;
  title: string;
  notes?: string;
  dueDate?: string;
  googleTaskListId: string;
  googleTaskId?: string;
  status?: "needsAction" | "completed";
  completed?: string;
};

export type ImportedGoogleTask = {
  googleTaskListId: string;
  googleTaskId: string;
  title: string;
  notes?: string;
  dueDate?: string;
  status: "needsAction" | "completed";
  completed?: string;
};

export type TasksSyncRequest =
  | { operation: "import"; dueMin?: string; dueMax?: string }
  | { operation: Exclude<TasksOperation, "import">; task: TasksSyncTask };

export type TasksSyncResponse = {
  ok: boolean;
  googleTaskId?: string;
  updated?: string;
  tasks?: ImportedGoogleTask[];
  errorMessage?: string;
};
```

- [ ] **Step 4: Implement Tasks client interface and REST client**

Create `supabase/functions/tasks-sync/google_tasks_client.ts`:

```ts
import type {
  ImportedGoogleTask,
  TasksSyncContext,
  TasksSyncTask,
} from "./types.ts";

export type GoogleTaskWriteResult = {
  id: string;
  updated?: string;
};

export type GoogleTasksImportResult = {
  tasks: ImportedGoogleTask[];
};

export type GoogleTasksClient = {
  importTasks(context: TasksSyncContext): Promise<GoogleTasksImportResult>;
  createTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTaskWriteResult>;
  updateTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTaskWriteResult>;
  deleteTask(task: TasksSyncTask, context: TasksSyncContext): Promise<void>;
};
```

Add `GoogleTasksRestClient` with `fetch` calls:

```ts
export type AccessTokenProvider = {
  accessTokenFor(userId: string): Promise<string>;
};

export class GoogleTasksRestClient implements GoogleTasksClient {
  constructor(private readonly tokens: AccessTokenProvider) {}

  async importTasks(context: TasksSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const listResponse = await fetch("https://tasks.googleapis.com/tasks/v1/users/@me/lists", {
      headers: { authorization: `Bearer ${accessToken}` },
    });
    const lists = await parseGoogleJson(listResponse);
    const tasks: ImportedGoogleTask[] = [];
    for (const list of lists.items ?? []) {
      const tasksUrl = `https://tasks.googleapis.com/tasks/v1/lists/${encodeURIComponent(list.id)}/tasks?showCompleted=true&showHidden=false`;
      const taskResponse = await fetch(tasksUrl, {
        headers: { authorization: `Bearer ${accessToken}` },
      });
      const taskJson = await parseGoogleJson(taskResponse);
      for (const item of taskJson.items ?? []) {
        tasks.push(taskFromJson(list.id, item));
      }
    }
    return { tasks };
  }

  async createTask(task: TasksSyncTask, context: TasksSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await fetch(
      `https://tasks.googleapis.com/tasks/v1/lists/${encodeURIComponent(task.googleTaskListId)}/tasks`,
      {
        method: "POST",
        headers: {
          authorization: `Bearer ${accessToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify(taskBody(task)),
      },
    );
    return taskWriteResult(await parseGoogleJson(response));
  }

  async updateTask(task: TasksSyncTask, context: TasksSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await fetch(
      `https://tasks.googleapis.com/tasks/v1/lists/${encodeURIComponent(task.googleTaskListId)}/tasks/${encodeURIComponent(task.googleTaskId!)}`,
      {
        method: "PATCH",
        headers: {
          authorization: `Bearer ${accessToken}`,
          "content-type": "application/json",
        },
        body: JSON.stringify(taskBody(task)),
      },
    );
    return taskWriteResult(await parseGoogleJson(response));
  }

  async deleteTask(task: TasksSyncTask, context: TasksSyncContext) {
    const accessToken = await this.tokens.accessTokenFor(context.userId);
    const response = await fetch(
      `https://tasks.googleapis.com/tasks/v1/lists/${encodeURIComponent(task.googleTaskListId)}/tasks/${encodeURIComponent(task.googleTaskId!)}`,
      { method: "DELETE", headers: { authorization: `Bearer ${accessToken}` } },
    );
    if (!response.ok && response.status !== 404) {
      throw new Error(await response.text());
    }
  }
}

function taskBody(task: TasksSyncTask) {
  return {
    title: task.title,
    notes: task.notes,
    due: task.dueDate == null ? undefined : `${task.dueDate}T00:00:00.000Z`,
    status: task.status,
    completed: task.completed,
  };
}

function taskFromJson(taskListId: string, json: Record<string, unknown>): ImportedGoogleTask {
  const due = typeof json.due === "string" ? json.due.substring(0, 10) : undefined;
  return {
    googleTaskListId: taskListId,
    googleTaskId: String(json.id),
    title: typeof json.title === "string" && json.title.trim().length > 0
      ? json.title
      : "Untitled task",
    notes: typeof json.notes === "string" ? json.notes : undefined,
    dueDate: due,
    status: json.status === "completed" ? "completed" : "needsAction",
    completed: typeof json.completed === "string" ? json.completed : undefined,
  };
}

async function parseGoogleJson(response: Response): Promise<Record<string, unknown>> {
  if (!response.ok) {
    throw new Error(await response.text());
  }
  if (response.status === 204) {
    return {};
  }
  return await response.json() as Record<string, unknown>;
}

function taskWriteResult(json: Record<string, unknown>): GoogleTaskWriteResult {
  const id = json.id;
  if (typeof id !== "string" || id.trim().length === 0) {
    throw new Error("Google Tasks response missing task id");
  }
  return {
    id,
    updated: typeof json.updated === "string" ? json.updated : undefined,
  };
}
```

- [ ] **Step 5: Implement Tasks handler**

Create `supabase/functions/tasks-sync/index.ts` with switch:

```ts
export async function handleTasksSync(
  request: TasksSyncRequest,
  google: GoogleTasksClient,
  context: TasksSyncContext,
): Promise<TasksSyncResponse> {
  try {
    switch (request.operation) {
      case "import":
        return { ok: true, ...(await google.importTasks(context)) };
      case "create": {
        const result = await google.createTask(request.task, context);
        return { ok: true, googleTaskId: result.id, updated: result.updated };
      }
      case "update":
      case "complete": {
        if (!request.task.googleTaskId?.trim()) {
          return {
            ok: false,
            errorMessage: `googleTaskId is required for ${request.operation}`,
          };
        }
        const result = await google.updateTask(request.task, context);
        return { ok: true, googleTaskId: result.id, updated: result.updated };
      }
      case "delete":
        if (!request.task.googleTaskId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleTaskId is required for delete",
          };
        }
        await google.deleteTask(request.task, context);
        return { ok: true, googleTaskId: request.task.googleTaskId };
      default:
        return { ok: false, errorMessage: "Unsupported tasks operation" };
    }
  } catch (error) {
    return {
      ok: false,
      errorMessage: error instanceof Error ? error.message : "Tasks sync failed",
    };
  }
}
```

Reuse `_shared/auth.ts` for HTTP auth and CORS.

- [ ] **Step 6: Verify Tasks tests pass**

Run: `deno test --allow-env --allow-net supabase/functions/tasks-sync/index_test.ts`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add supabase/functions/tasks-sync
git commit -m "feat: add google tasks sync function"
```

## Task 6: Repository Routing, Imports, And Completion

**Files:**
- Modify: `lib/features/calendar/data/calendar_repository.dart`
- Modify: `lib/features/calendar/application/calendar_controller.dart`
- Modify: `lib/features/calendar/data/supabase_calendar_repository.dart`
- Modify: `lib/features/calendar/data/sample_calendar_repository.dart`
- Modify: `test/features/calendar/data/supabase_calendar_repository_test.dart`
- Modify: `test/features/calendar/application/calendar_controller_test.dart`

- [ ] **Step 1: Add failing repository tests**

Add to `test/features/calendar/data/supabase_calendar_repository_test.dart`:

```dart
test('task create invokes tasks-sync instead of calendar-sync', () async {
  final gateway = _FakeSupabaseCalendarGateway()
    ..syncResponse = {
      'ok': true,
      'googleTaskId': 'task-created-1',
      'updated': '2026-05-22T10:00:00.000Z',
    };
  final repository = SupabaseCalendarRepository.withGateway(gateway);

  final created = await repository.createCard(_unsyncedTask());

  expect(gateway.invokedFunctions.single, 'tasks-sync');
  expect(gateway.syncBodies.single['operation'], 'create');
  expect(gateway.syncBodies.single['task']['dueDate'], '2026-05-22');
  expect(created.googleTaskId, 'task-created-1');
});

test('event create still invokes calendar-sync', () async {
  final gateway = _FakeSupabaseCalendarGateway()
    ..syncResponse = {
      'ok': true,
      'googleEventId': 'google-created-1',
      'updated': '2026-05-19T10:01:00.000Z',
    };
  final repository = SupabaseCalendarRepository.withGateway(gateway);

  await repository.createCard(_unsyncedCard());

  expect(gateway.invokedFunctions.single, 'calendar-sync');
});

test('complete task invokes tasks-sync complete operation', () async {
  final gateway = _FakeSupabaseCalendarGateway()
    ..cards['task-1'] = _cardRow(_existingTask())
    ..syncResponse = {
      'ok': true,
      'googleTaskId': 'google-task-1',
      'updated': '2026-05-22T15:00:00.000Z',
    };
  final repository = SupabaseCalendarRepository.withGateway(
    gateway,
    clock: () => DateTime.utc(2026, 5, 22, 15),
  );

  await repository.completeCard('task-1', isCompleted: true);

  expect(gateway.invokedFunctions.single, 'tasks-sync');
  expect(gateway.syncBodies.single['operation'], 'complete');
  expect(gateway.syncBodies.single['task']['status'], 'completed');
});
```

Add helpers:

```dart
TimelineCard _unsyncedTask() => TimelineCard(
  id: 'task-new',
  threadId: 'thread-1',
  title: 'Pay bill',
  kind: TimelineCardKind.task,
  start: DateTime.utc(2026, 5, 22, 9),
  end: DateTime.utc(2026, 5, 22, 10),
  syncStatus: const SyncStatus.synced(),
);

TimelineCard _existingTask() => TimelineCard(
  id: 'task-1',
  threadId: 'thread-1',
  title: 'Pay bill',
  kind: TimelineCardKind.task,
  start: DateTime.utc(2026, 5, 22, 9),
  end: DateTime.utc(2026, 5, 22, 10),
  googleTaskListId: '@default',
  googleTaskId: 'google-task-1',
  googleTaskStatus: GoogleTaskStatus.needsAction,
  syncStatus: const SyncStatus.synced(),
);
```

- [ ] **Step 2: Update fake gateway to track function names**

In `_FakeSupabaseCalendarGateway`, add:

```dart
final invokedFunctions = <String>[];
```

Modify `invokeFunction`:

```dart
invokedFunctions.add(name);
syncBodies.add(Map<String, dynamic>.from(body));
```

- [ ] **Step 3: Run repository tests to verify failure**

Run: `flutter test test/features/calendar/data/supabase_calendar_repository_test.dart`

Expected: FAIL because routing methods are missing.

- [ ] **Step 4: Extend repository interface and controller**

Modify `CalendarRepository`:

```dart
Future<void> refreshGoogle();

Future<void> completeCard(String cardId, {required bool isCompleted});
```

Modify `CalendarController`:

```dart
Future<void> refreshGoogle() async {
  await _runMutation(() => _repository.refreshGoogle());
}

Future<void> completeCard(String cardId, {required bool isCompleted}) async {
  await _runMutation(
    () => _repository.completeCard(cardId, isCompleted: isCompleted),
  );
}
```

- [ ] **Step 5: Implement sample repository methods**

Add to `SampleCalendarRepository`:

```dart
@override
Future<void> refreshGoogle() async {}

@override
Future<void> completeCard(String cardId, {required bool isCompleted}) async {
  final index = _cardIndex(cardId);
  final card = _cards[index];
  if (card.kind != TimelineCardKind.task) {
    return;
  }
  _cards[index] = (isCompleted
          ? card.completedTask(_clock().toUtc())
          : card.reopenedTask())
      .copyWith(syncStatus: const SyncStatus.pending('complete'));
}
```

- [ ] **Step 6: Route writes in Supabase repository**

Add constants:

```dart
static const _tasksSyncFunctionName = 'tasks-sync';
static const _defaultTaskListId = '@default';
static const _importedGoogleThreadId = '00000000-0000-4000-8000-000000000001';
static const Uuid _uuid = Uuid();
```

Add imports:

```dart
import 'package:uuid/uuid.dart';
```

Add routing helpers:

```dart
bool _usesTasksSync(TimelineCard card) => card.kind == TimelineCardKind.task;

Future<TimelineCard> _writeRemote({
  required String operation,
  required TimelineCard card,
}) {
  return _usesTasksSync(card)
      ? _writeGoogleTask(operation: operation, card: card)
      : _writeGoogleCalendar(operation: operation, card: card);
}
```

Rename current `_writeGoogle` to `_writeGoogleCalendar`, then add:

```dart
Future<TimelineCard> _writeGoogleTask({
  required String operation,
  required TimelineCard card,
}) async {
  final Object? data;
  try {
    data = await _gateway.invokeFunction(
      _tasksSyncFunctionName,
      body: {'operation': operation, 'task': _tasksSyncTask(card)},
    );
  } on FunctionException catch (error) {
    return card.copyWith(syncStatus: SyncStatus.failed(_messageFrom(error)));
  } catch (_) {
    return card.copyWith(
      syncStatus: const SyncStatus.failed('Google Tasks write failed'),
    );
  }
  if (data is! Map || data['ok'] != true) {
    final message = data is Map ? data['errorMessage'] : null;
    return card.copyWith(
      syncStatus: SyncStatus.failed(
        message is String && message.isNotEmpty
            ? message
            : 'Google Tasks write failed',
      ),
    );
  }
  final googleTaskId = data['googleTaskId'];
  if ((operation == 'create' || operation == 'update' || operation == 'complete') &&
      (googleTaskId is! String || googleTaskId.trim().isEmpty)) {
    return card.copyWith(
      syncStatus: const SyncStatus.failed('Google Tasks response missing task id'),
    );
  }
  return card.copyWith(
    googleTaskListId: card.googleTaskListId ?? _defaultTaskListId,
    googleTaskId: googleTaskId is String && googleTaskId.trim().isNotEmpty
        ? googleTaskId.trim()
        : card.googleTaskId,
    syncStatus: const SyncStatus.synced(),
  );
}

Map<String, dynamic> _tasksSyncTask(TimelineCard card) {
  return {
    'id': card.id,
    'title': card.title,
    'notes': card.notes,
    'dueDate': _taskDueDate(card.start),
    'googleTaskListId': card.googleTaskListId ?? _defaultTaskListId,
    'googleTaskId': card.googleTaskId,
    'status': card.googleTaskStatus?.name,
    'completed': card.googleTaskCompletedAt?.toUtc().toIso8601String(),
  };
}

String _taskDueDate(DateTime value) {
  final utc = value.toUtc();
  return '${utc.year.toString().padLeft(4, '0')}-'
      '${utc.month.toString().padLeft(2, '0')}-'
      '${utc.day.toString().padLeft(2, '0')}';
}
```

Change `createCard`, `updateCard`, and `deleteCard` to call `_writeRemote`.

Extend `SupabaseCalendarGateway`:

```dart
Future<Map<String, dynamic>?> findCardByGoogleEvent({
  required String ownerId,
  required String googleCalendarId,
  required String googleEventId,
});

Future<Map<String, dynamic>?> findCardByGoogleTask({
  required String ownerId,
  required String googleTaskListId,
  required String googleTaskId,
});

Future<Map<String, dynamic>> upsertThreadRow(Map<String, dynamic> row);
```

Implement in `SupabaseCalendarClientGateway`:

```dart
@override
Future<Map<String, dynamic>?> findCardByGoogleEvent({
  required String ownerId,
  required String googleCalendarId,
  required String googleEventId,
}) async {
  final rows = await _client
      .from('timeline_cards')
      .select()
      .eq('owner_id', ownerId)
      .eq('google_calendar_id', googleCalendarId)
      .eq('google_event_id', googleEventId)
      .limit(1);
  final list = _rows(rows);
  return list.isEmpty ? null : list.single;
}

@override
Future<Map<String, dynamic>?> findCardByGoogleTask({
  required String ownerId,
  required String googleTaskListId,
  required String googleTaskId,
}) async {
  final rows = await _client
      .from('timeline_cards')
      .select()
      .eq('owner_id', ownerId)
      .eq('google_task_list_id', googleTaskListId)
      .eq('google_task_id', googleTaskId)
      .limit(1);
  final list = _rows(rows);
  return list.isEmpty ? null : list.single;
}

@override
Future<Map<String, dynamic>> upsertThreadRow(Map<String, dynamic> row) async {
  final stored = await _client
      .from('calendar_threads')
      .upsert(row)
      .select()
      .single();
  return _row(stored);
}
```

- [ ] **Step 7: Implement `completeCard` and `refreshGoogle`**

Add:

```dart
@override
Future<void> completeCard(String cardId, {required bool isCompleted}) async {
  final ownerId = _ownerId;
  final card = await _loadCard(cardId: cardId, ownerId: ownerId);
  if (card.kind != TimelineCardKind.task) {
    return;
  }
  final changed = (isCompleted
          ? card.completedTask(_clock().toUtc())
          : card.reopenedTask())
      .copyWith(syncStatus: const SyncStatus.pending('complete'));
  await _gateway.updateCard(
    id: cardId,
    ownerId: ownerId,
    row: SupabaseCalendarMapper.cardToRow(changed, ownerId),
  );
  final synced = await _writeGoogleTask(operation: 'complete', card: changed);
  await _gateway.updateCard(
    id: cardId,
    ownerId: ownerId,
    row: SupabaseCalendarMapper.cardToRow(synced, ownerId),
  );
}

@override
Future<void> refreshGoogle() async {
  final ownerId = _ownerId;
  final calendarData = await _gateway.invokeFunction(_calendarSyncFunctionName, body: {
    'operation': 'import',
    'startsAt': DateTime.utc(1970).toIso8601String(),
    'endsAt': DateTime.utc(2100).toIso8601String(),
  });
  if (calendarData is Map && calendarData['events'] is List) {
    for (final event in calendarData['events'] as List) {
      if (event is Map<String, dynamic>) {
        await _upsertImportedCalendarEvent(ownerId, event);
      }
    }
  }
  final tasksData = await _gateway.invokeFunction(_tasksSyncFunctionName, body: {
    'operation': 'import',
  });
  if (tasksData is Map && tasksData['tasks'] is List) {
    for (final task in tasksData['tasks'] as List) {
      if (task is Map<String, dynamic>) {
        await _upsertImportedGoogleTask(ownerId, task);
      }
    }
  }
}

Future<void> _upsertImportedCalendarEvent(
  String ownerId,
  Map<String, dynamic> event,
) async {
  final googleEventId = event['googleEventId'] as String;
  final existing = await _gateway.findCardByGoogleEvent(
    ownerId: ownerId,
    googleCalendarId: event['googleCalendarId'] as String,
    googleEventId: googleEventId,
  );
  final card = TimelineCard(
    id: existing?['id'] as String? ?? _uuid.v4(),
    threadId: existing?['thread_id'] as String? ?? await _ensureImportedThread(ownerId),
    title: event['title'] as String,
    notes: event['notes'] as String?,
    kind: TimelineCardKind.event,
    start: DateTime.parse(event['startsAt'] as String).toUtc(),
    end: DateTime.parse(event['endsAt'] as String).toUtc(),
    googleCalendarId: event['googleCalendarId'] as String,
    googleEventId: googleEventId,
    syncStatus: const SyncStatus.synced(),
  );
  if (existing == null) {
    await _gateway.insertCard(SupabaseCalendarMapper.cardToRow(card, ownerId));
  } else {
    await _gateway.updateCard(
      id: card.id,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(card, ownerId),
    );
  }
}

Future<String> _ensureImportedThread(String ownerId) async {
  final row = await _gateway.upsertThreadRow({
    'id': _importedGoogleThreadId,
    'owner_id': ownerId,
    'name': 'Google imports',
    'thread_group': 'Google',
    'color': '2563EB',
  });
  return row['id'] as String;
}

Future<void> _upsertImportedGoogleTask(
  String ownerId,
  Map<String, dynamic> task,
) async {
  final googleTaskId = task['googleTaskId'] as String;
  final existing = await _gateway.findCardByGoogleTask(
    ownerId: ownerId,
    googleTaskListId: task['googleTaskListId'] as String,
    googleTaskId: googleTaskId,
  );
  final dueDate = DateTime.parse('${task['dueDate'] ?? '2026-05-22'}T09:00:00.000Z');
  final card = TimelineCard(
    id: existing?['id'] as String? ?? _uuid.v4(),
    threadId: existing?['thread_id'] as String? ?? await _ensureImportedThread(ownerId),
    title: task['title'] as String,
    notes: task['notes'] as String?,
    kind: TimelineCardKind.task,
    start: dueDate,
    end: dueDate.add(const Duration(hours: 1)),
    googleTaskListId: task['googleTaskListId'] as String,
    googleTaskId: googleTaskId,
    googleTaskStatus: GoogleTaskStatus.fromName(task['status'] as String?),
    googleTaskCompletedAt: task['completed'] == null
        ? null
        : DateTime.parse(task['completed'] as String).toUtc(),
    syncStatus: const SyncStatus.synced(),
  );
  if (existing == null) {
    await _gateway.insertCard(SupabaseCalendarMapper.cardToRow(card, ownerId));
  } else {
    await _gateway.updateCard(
      id: card.id,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(card, ownerId),
    );
  }
}
```

- [ ] **Step 8: Verify repository tests pass**

Run: `flutter test test/features/calendar/data/supabase_calendar_repository_test.dart test/features/calendar/application/calendar_controller_test.dart`

Expected: PASS.

- [ ] **Step 9: Commit**

```bash
git add lib/features/calendar/data lib/features/calendar/application test/features/calendar/data test/features/calendar/application
git commit -m "feat: route google calendar and task sync"
```

## Task 7: UI Auth State, Connect, Refresh, And Complete Controls

**Files:**
- Modify: `lib/app/threaded_calendar_app.dart`
- Modify: `lib/main.dart`
- Modify: `lib/features/calendar/presentation/calendar_home_screen.dart`
- Modify: `lib/features/calendar/presentation/timeline/timeline_card_view.dart`
- Modify: `lib/features/calendar/presentation/mobile/focused_day_view.dart`
- Modify: `test/features/calendar/presentation/calendar_home_screen_test.dart`

- [ ] **Step 1: Write failing UI tests**

Add to `test/features/calendar/presentation/calendar_home_screen_test.dart`:

```dart
testWidgets('signed out Supabase mode shows Connect Google', (tester) async {
  await _pumpHome(
    tester,
    repository: SampleCalendarRepository(),
    authState: GoogleConnectionState.signedOut,
  );

  expect(find.text('Connect Google'), findsOneWidget);
  expect(find.text('Sample mode'), findsNothing);
});

testWidgets('connected mode shows refresh action', (tester) async {
  await _pumpHome(
    tester,
    repository: SampleCalendarRepository(),
    authState: GoogleConnectionState.connected,
  );

  expect(find.byTooltip('Refresh Google'), findsOneWidget);
});

testWidgets('task card can be marked complete', (tester) async {
  final repository = _CompletingRepository();
  await _pumpHome(tester, repository: repository);

  await tester.tap(find.byTooltip('Complete task').first);
  await tester.pumpAndSettle();

  expect(repository.completedCardIds, ['quote']);
});
```

- [ ] **Step 2: Run UI tests to verify failure**

Run: `flutter test test/features/calendar/presentation/calendar_home_screen_test.dart`

Expected: FAIL because UI auth controls do not exist.

- [ ] **Step 3: Wire app config and Supabase client**

Modify `lib/main.dart`:

```dart
void main() {
  final config = AppConfig.fromEnvironment();
  runApp(ProviderScope(child: ThreadedCalendarApp(config: config)));
}
```

Modify `ThreadedCalendarApp` constructor:

```dart
ThreadedCalendarApp({required AppConfig config, super.key})
  : _config = config;

final AppConfig _config;
```

Pass `_config` to `CalendarHomeScreen`.

- [ ] **Step 4: Add auth UI to home screen**

Add constructor inputs:

```dart
const CalendarHomeScreen({
  this.repository,
  this.config = const AppConfig(supabaseUrl: '', supabaseAnonKey: ''),
  this.googleAuthController,
  super.key,
});
```

Add app bar actions before archive:

```dart
if (_googleState == GoogleConnectionState.signedOut)
  TextButton.icon(
    onPressed: _connectGoogle,
    icon: const Icon(Icons.login),
    label: const Text('Connect Google'),
  ),
if (_googleState == GoogleConnectionState.connected)
  IconButton(
    tooltip: 'Refresh Google',
    icon: const Icon(Icons.sync),
    onPressed: _refreshGoogle,
  ),
```

Add methods:

```dart
Future<void> _connectGoogle() async {
  final controller = widget.googleAuthController;
  if (controller == null) return;
  await controller.connect(redirectTo: Uri.base.removeFragment().toString());
}

Future<void> _refreshGoogle() async {
  await _runMutation(() => _controller.refreshGoogle());
}
```

- [ ] **Step 5: Add task completion icon**

In `TimelineCardView`, show a checkbox icon when `card.kind == TimelineCardKind.task`:

```dart
IconButton(
  tooltip: card.isCompletedTask ? 'Reopen task' : 'Complete task',
  icon: Icon(
    card.isCompletedTask
        ? Icons.check_circle
        : Icons.radio_button_unchecked,
  ),
  onPressed: onCompleteTask == null ? null : () => onCompleteTask!(card),
),
```

Thread the callback through `WeekTimelineView` and `FocusedDayView`.

- [ ] **Step 6: Verify UI tests pass**

Run: `flutter test test/features/calendar/presentation/calendar_home_screen_test.dart`

Expected: PASS.

- [ ] **Step 7: Commit**

```bash
git add lib/main.dart lib/app/threaded_calendar_app.dart lib/features/calendar/presentation test/features/calendar/presentation/calendar_home_screen_test.dart
git commit -m "feat: add google connect and task controls"
```

## Task 8: Documentation And End-To-End Verification

**Files:**
- Modify: `docs/setup/google-calendar.md`
- Modify: `docs/setup/supabase.md`

- [ ] **Step 1: Update Google setup docs**

Modify `docs/setup/google-calendar.md` with:

```markdown
# Google Calendar And Tasks Setup

1. Create a Google Cloud project.
2. Enable Google Calendar API and Google Tasks API.
3. Configure OAuth consent for personal testing and add your Google account as a test user.
4. Add the Supabase callback URL: `https://<project-ref>.supabase.co/auth/v1/callback`.
5. Configure Supabase Google Auth with the Google client id and secret.
6. The app requests:
   - `https://www.googleapis.com/auth/calendar.calendarlist.readonly`
   - `https://www.googleapis.com/auth/calendar.events.owned`
   - `https://www.googleapis.com/auth/tasks`
7. Local web redirects must include the dev server URL, for example `http://127.0.0.1:56691/`.
```

- [ ] **Step 2: Update Supabase setup docs**

Modify `docs/setup/supabase.md` with:

```markdown
Run the web app with:

```bash
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

Deploy functions:

```bash
supabase functions deploy google-token-bootstrap
supabase functions deploy calendar-sync
supabase functions deploy tasks-sync
```

Set required secrets:

```bash
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=<service-role-key>
supabase secrets set GOOGLE_CLIENT_ID=<google-client-id>
supabase secrets set GOOGLE_CLIENT_SECRET=<google-client-secret>
```
```

- [ ] **Step 3: Run formatting and unit tests**

Run:

```bash
dart format lib test
flutter test
deno test --allow-env --allow-net supabase/functions/calendar-sync/index_test.ts supabase/functions/tasks-sync/index_test.ts supabase/functions/google-token-bootstrap/index_test.ts
flutter analyze
```

Expected:

- `dart format` exits 0.
- `flutter test` passes all tests.
- `deno test` passes all Edge Function tests.
- `flutter analyze` reports no issues.

- [ ] **Step 4: Build web app**

Run: `flutter build web --release`

Expected: build succeeds and outputs `build/web`.

- [ ] **Step 5: Browser smoke test**

Run static server:

```bash
python -m http.server 56691 --directory build/web
```

Open `http://127.0.0.1:56691/` in the in-app browser and verify:

- Sample mode loads when no Supabase env values were built in.
- No console errors on first paint.
- Calendar timeline still renders.
- Archive icon remains available.

- [ ] **Step 6: Commit**

```bash
git add docs/setup/google-calendar.md docs/setup/supabase.md
git commit -m "docs: document google calendar tasks setup"
```

## Final Verification Checklist

- [ ] `git status --short` is clean.
- [ ] `flutter test` passes.
- [ ] `flutter analyze` passes.
- [ ] `deno test --allow-env --allow-net supabase/functions/calendar-sync/index_test.ts supabase/functions/tasks-sync/index_test.ts supabase/functions/google-token-bootstrap/index_test.ts` passes.
- [ ] `flutter build web --release` passes.
- [ ] In-app browser loads the built web app at `http://127.0.0.1:56691/`.
- [ ] The app has a visible Google connection path.
- [ ] Event/reminder cards route to Calendar sync.
- [ ] Task cards route to Tasks sync.
- [ ] Archive and restore do not delete Google Calendar events or Google Tasks.
