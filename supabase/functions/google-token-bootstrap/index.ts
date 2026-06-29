import {
  contextFromAuthorization,
  corsHeaders,
  jsonResponse,
  type SupabaseUserContext,
} from "../_shared/auth.ts";
import {
  type GoogleTokenStore,
  supabaseGoogleTokenStore,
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
  if (
    typeof request.providerToken !== "string" ||
    !request.providerToken.trim()
  ) {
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
    ? request.requiredScopes
      .filter((scope): scope is string =>
        typeof scope === "string" && scope.trim().length > 0
      )
      .map((scope) => scope.trim())
    : [];
  const expiresAt = expiresAtFromExpiresIn(request.expiresIn, nowSeconds());

  await store.save({
    userId: context.userId,
    accessToken: request.providerToken.trim(),
    refreshToken: request.providerRefreshToken.trim(),
    expiresAt,
    scopes: requiredScopes,
  });
  return { ok: true };
}

function expiresAtFromExpiresIn(
  expiresIn: unknown,
  nowSeconds: number,
): number | null {
  if (
    typeof expiresIn !== "number" ||
    !Number.isFinite(expiresIn) ||
    expiresIn <= 0
  ) {
    return null;
  }

  const expiresAt = nowSeconds + expiresIn;
  const expiresAtMillis = expiresAt * 1000;
  if (
    !Number.isFinite(expiresAt) ||
    !Number.isSafeInteger(expiresAt) ||
    expiresAt <= 0 ||
    !Number.isFinite(expiresAtMillis) ||
    !Number.isSafeInteger(expiresAtMillis) ||
    expiresAtMillis > 8_640_000_000_000_000
  ) {
    return null;
  }

  return expiresAt;
}

export async function handleHttpRequest(
  request: Request,
  store?: GoogleTokenStore,
): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ ok: false, errorMessage: "POST required" }, {
      status: 405,
    });
  }

  const context = contextFromAuthorization(
    request.headers.get("authorization"),
  );
  if (context == null) {
    return jsonResponse(
      { ok: false, errorMessage: "Authenticated user is required" },
      { status: 401 },
    );
  }

  let body: unknown;
  try {
    body = await request.json();
  } catch (_) {
    return jsonResponse({ ok: false, errorMessage: "Invalid JSON body" }, {
      status: 400,
    });
  }

  if (body == null || typeof body !== "object" || Array.isArray(body)) {
    return jsonResponse({
      ok: false,
      errorMessage: "JSON object body required",
    }, {
      status: 400,
    });
  }

  try {
    return jsonResponse(
      await handleTokenBootstrap(
        body as TokenBootstrapRequest,
        context,
        store ?? supabaseGoogleTokenStore(),
      ),
    );
  } catch (error) {
    console.error("Token storage failed", error);
    return jsonResponse({ ok: false, errorMessage: "Token storage failed" }, {
      status: 500,
    });
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleHttpRequest(request));
}
