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

function failingStore(): GoogleTokenStore {
  return {
    save: async () => {
      throw new Error("should not save");
    },
    load: async () => null,
  };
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

Deno.test("ignores non-positive and non-finite token expirations", async () => {
  for (const expiresIn of [Number.NaN, Infinity, 0, -1]) {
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
        expiresIn,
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
      expiresAt: null,
      scopes: requiredScopes,
    }]);
  }
});

Deno.test("ignores huge finite token expirations outside date range", async () => {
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
      expiresIn: Number.MAX_VALUE,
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
    expiresAt: null,
    scopes: requiredScopes,
  }]);
});

Deno.test("rejects missing refresh token", async () => {
  const response = await handleTokenBootstrap(
    {
      providerToken: "google-access",
      providerRefreshToken: "",
      requiredScopes,
    },
    { userId: "user-1" },
    failingStore(),
  );

  assertEquals(response, {
    ok: false,
    errorCode: "reconnect_required",
    errorMessage: "Google refresh token is required",
  });
});

Deno.test("http handler accepts preflight requests", async () => {
  const response = await handleHttpRequest(
    new Request("http://localhost/google-token-bootstrap", {
      method: "OPTIONS",
    }),
  );

  assertEquals(response.status, 204);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(
    response.headers.get("access-control-allow-methods"),
    "POST, OPTIONS",
  );
});

Deno.test("http handler rejects non-post requests", async () => {
  const response = await handleHttpRequest(
    new Request("http://localhost/google-token-bootstrap"),
  );

  assertEquals(response.status, 405);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "POST required",
  });
});

Deno.test("http handler requires an authenticated user", async () => {
  const response = await handleHttpRequest(
    new Request("http://localhost/google-token-bootstrap", {
      method: "POST",
      body: JSON.stringify({
        providerToken: "google-access",
        providerRefreshToken: "google-refresh",
        requiredScopes,
      }),
    }),
    failingStore(),
  );

  assertEquals(response.status, 401);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "Authenticated user is required",
  });
});

Deno.test("http handler rejects malformed bearer tokens", async () => {
  for (
    const authorization of [
      "Bearer header.payload",
      "Bearer header.not-base64.signature",
      supabaseVerifiedAuthorizationHeader(" "),
      "bearer header.payload.signature",
    ]
  ) {
    const response = await handleHttpRequest(
      new Request("http://localhost/google-token-bootstrap", {
        method: "POST",
        headers: { authorization },
        body: JSON.stringify({
          providerToken: "google-access",
          providerRefreshToken: "google-refresh",
          requiredScopes,
        }),
      }),
      failingStore(),
    );

    assertEquals(response.status, 401);
    assertEquals(response.headers.get("access-control-allow-origin"), "*");
    assertEquals(await response.json(), {
      ok: false,
      errorMessage: "Authenticated user is required",
    });
  }
});

Deno.test("http handler rejects invalid json bodies", async () => {
  const response = await handleHttpRequest(
    new Request("http://localhost/google-token-bootstrap", {
      method: "POST",
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: "{",
    }),
    failingStore(),
  );

  assertEquals(response.status, 400);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "Invalid JSON body",
  });
});

Deno.test("http handler rejects non-object json bodies", async () => {
  for (const body of [null, [], "not-an-object"]) {
    const response = await handleHttpRequest(
      new Request("http://localhost/google-token-bootstrap", {
        method: "POST",
        headers: { authorization: supabaseVerifiedAuthorizationHeader() },
        body: JSON.stringify(body),
      }),
      failingStore(),
    );

    assertEquals(response.status, 400);
    assertEquals(response.headers.get("access-control-allow-origin"), "*");
    assertEquals(await response.json(), {
      ok: false,
      errorMessage: "JSON object body required",
    });
  }
});

Deno.test("http handler returns reconnect required for missing access token", async () => {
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
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: JSON.stringify({
        providerRefreshToken: "google-refresh",
        requiredScopes,
      }),
    }),
    store,
  );

  assertEquals(response.status, 200);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorCode: "reconnect_required",
    errorMessage: "Google access token is required",
  });
  assertEquals(saved, []);
});

Deno.test("http handler returns controlled error when token storage fails", async () => {
  const originalConsoleError = console.error;
  const errors: unknown[] = [];
  console.error = (...args: unknown[]) => {
    errors.push(args);
  };
  try {
    const response = await handleHttpRequest(
      new Request("http://localhost/google-token-bootstrap", {
        method: "POST",
        headers: { authorization: supabaseVerifiedAuthorizationHeader() },
        body: JSON.stringify({
          providerToken: "google-access",
          providerRefreshToken: "google-refresh",
          requiredScopes,
        }),
      }),
      {
        save: async () => {
          throw new Error("database unavailable");
        },
        load: async () => null,
      },
    );

    assertEquals(response.status, 500);
    assertEquals(response.headers.get("access-control-allow-origin"), "*");
    assertEquals(await response.json(), {
      ok: false,
      errorMessage: "Token storage failed",
    });
    assertEquals(errors.length, 1);
  } finally {
    console.error = originalConsoleError;
  }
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
