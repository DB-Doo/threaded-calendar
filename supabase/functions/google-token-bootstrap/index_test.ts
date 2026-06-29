import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleHttpRequest, handleTokenBootstrap } from "./index.ts";
import type { GoogleTokenStore } from "../_shared/google_tokens.ts";

const requiredScopes = [
  "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
  "https://www.googleapis.com/auth/calendar.events.owned",
  "https://www.googleapis.com/auth/tasks",
];

function supabaseVerifiedAuthorizationHeader(userId = "user-1"): string {
  const encode = (value: unknown) =>
    btoa(JSON.stringify(value))
      .replaceAll("=", "")
      .replaceAll("+", "-")
      .replaceAll("/", "_");
  return `Bearer ${encode({ alg: "none" })}.${encode({ sub: userId })}.`;
}

Deno.test("stores transient provider tokens for authenticated user", async () => {
  const saved: unknown[] = [];
  const store: GoogleTokenStore = {
    save: async (tokenSet) => {
      saved.push(tokenSet);
    },
    load: async () => null,
  };

  const response = await handleTokenBootstrap(
    {
      providerToken: "google-access",
      providerRefreshToken: "google-refresh",
      requiredScopes,
    },
    { userId: "user-1" },
    store,
  );

  assertEquals(response, { ok: true });
  assertEquals(saved, [{
    userId: "user-1",
    accessToken: "google-access",
    refreshToken: "google-refresh",
    expiresAt: null,
    scopes: requiredScopes,
  }]);
});

Deno.test("stores token expiration when supplied by an older client", async () => {
  const saved: unknown[] = [];
  const store: GoogleTokenStore = {
    save: async (tokenSet) => {
      saved.push(tokenSet);
    },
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

Deno.test("http handler stores tokens for the authorization user", async () => {
  const saved: unknown[] = [];
  const store: GoogleTokenStore = {
    save: async (tokenSet) => {
      saved.push(tokenSet);
    },
    load: async () => null,
  };

  const response = await handleHttpRequest(
    new Request("http://localhost/google-token-bootstrap", {
      method: "POST",
      headers: {
        authorization: supabaseVerifiedAuthorizationHeader("user-http"),
      },
      body: JSON.stringify({
        providerToken: "google-access",
        providerRefreshToken: "google-refresh",
        requiredScopes,
      }),
    }),
    store,
  );

  assertEquals(response.status, 200);
  assertEquals(await response.json(), { ok: true });
  assertEquals(saved, [{
    userId: "user-http",
    accessToken: "google-access",
    refreshToken: "google-refresh",
    expiresAt: null,
    scopes: requiredScopes,
  }]);
});
