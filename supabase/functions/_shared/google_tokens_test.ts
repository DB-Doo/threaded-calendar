import {
  assertEquals,
  assertRejects,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  googleCalendarAccessTokenProvider,
  googleCalendarReconnectError,
  type GoogleStoredTokenSet,
  type GoogleTokenStore,
} from "./google_tokens.ts";

function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return new Response(JSON.stringify(body), {
    status: init.status ?? 200,
    headers: { "content-type": "application/json", ...init.headers },
  });
}

function storeFor(
  tokenSet: GoogleStoredTokenSet | null,
  saved: GoogleStoredTokenSet[] = [],
): GoogleTokenStore {
  return {
    load: () => Promise.resolve(tokenSet),
    save: (savedTokenSet) => {
      saved.push(savedTokenSet);
      return Promise.resolve();
    },
  };
}

Deno.test("googleCalendarAccessTokenProvider returns valid unexpired stored token", async () => {
  const saved: GoogleStoredTokenSet[] = [];
  const provider = googleCalendarAccessTokenProvider({
    store: storeFor({
      userId: "user-1",
      accessToken: "stored-access-token",
      refreshToken: "stored-refresh-token",
      expiresAt: 1_800,
      scopes: ["calendar"],
    }, saved),
    now: () => new Date(1_000_000),
    fetch: () => {
      throw new Error("refresh should not be called");
    },
  });

  const accessToken = await provider.accessTokenFor("user-1");

  assertEquals(accessToken, "stored-access-token");
  assertEquals(saved, []);
});

Deno.test("googleCalendarAccessTokenProvider refreshes expired and missing access tokens", async () => {
  const cases: Array<[string, GoogleStoredTokenSet]> = [
    [
      "expired",
      {
        userId: "user-1",
        accessToken: "expired-access-token",
        refreshToken: "stored-refresh-token",
        expiresAt: 1_100,
        scopes: ["old-scope"],
      },
    ],
    [
      "missing",
      {
        userId: "user-1",
        accessToken: null,
        refreshToken: "stored-refresh-token",
        expiresAt: null,
        scopes: ["old-scope"],
      },
    ],
  ];

  for (
    const [name, tokenSet] of cases
  ) {
    const saved: GoogleStoredTokenSet[] = [];
    const refreshRequests: Array<{
      url: string;
      method: string;
      body: string;
    }> = [];
    const refreshFetch: typeof fetch = (input, init) => {
      refreshRequests.push({
        url: String(input),
        method: init?.method ?? "GET",
        body: String(init?.body),
      });
      return Promise.resolve(jsonResponse({
        access_token: `${name}-new-access-token`,
        expires_in: 3600,
        scope: "calendar profile",
      }));
    };
    const provider = googleCalendarAccessTokenProvider({
      store: storeFor(tokenSet, saved),
      now: () => new Date(1_000_000),
      env: {
        get: (key: string) =>
          key === "GOOGLE_CLIENT_ID"
            ? "client-id"
            : key === "GOOGLE_CLIENT_SECRET"
            ? "client-secret"
            : undefined,
      },
      fetch: refreshFetch,
    });

    const accessToken = await provider.accessTokenFor("user-1");

    assertEquals(accessToken, `${name}-new-access-token`);
    assertEquals(refreshRequests, [{
      url: "https://oauth2.googleapis.com/token",
      method: "POST",
      body:
        "grant_type=refresh_token&refresh_token=stored-refresh-token&client_id=client-id&client_secret=client-secret",
    }]);
    assertEquals(saved, [{
      userId: "user-1",
      accessToken: `${name}-new-access-token`,
      refreshToken: "stored-refresh-token",
      expiresAt: 4_600,
      scopes: ["calendar", "profile"],
    }]);
  }
});

Deno.test("googleCalendarAccessTokenProvider maps refresh failures to reconnect error", async () => {
  const provider = googleCalendarAccessTokenProvider({
    store: storeFor({
      userId: "user-1",
      accessToken: "expired-access-token",
      refreshToken: "stored-refresh-token",
      expiresAt: 1,
      scopes: [],
    }),
    now: () => new Date(1_000_000),
    env: {
      get: (key: string) =>
        key === "GOOGLE_OAUTH_CLIENT_ID"
          ? "client-id"
          : key === "GOOGLE_OAUTH_CLIENT_SECRET"
          ? "client-secret"
          : undefined,
    },
    fetch: () =>
      Promise.resolve(new Response("invalid_grant", { status: 400 })),
  });

  await assertRejects(
    () => provider.accessTokenFor("user-1"),
    Error,
    googleCalendarReconnectError,
  );
});
