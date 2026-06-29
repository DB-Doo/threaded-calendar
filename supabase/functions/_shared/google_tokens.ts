import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

export type GoogleStoredTokenSet = {
  userId: string;
  accessToken: string | null;
  refreshToken: string | null;
  expiresAt: number | null;
  scopes: string[];
};

export type GoogleTokenStore = {
  load(userId: string): Promise<GoogleStoredTokenSet | null>;
  save(tokenSet: GoogleStoredTokenSet): Promise<void>;
};

export type GoogleAccessTokenProvider = {
  accessTokenFor(userId: string): Promise<string>;
};

type FetchLike = typeof fetch;

type EnvLike = {
  get(name: string): string | undefined;
};

export type GoogleCalendarAccessTokenProviderOptions = {
  store?: GoogleTokenStore;
  fetch?: FetchLike;
  now?: () => Date;
  env?: EnvLike;
  refreshSkewSeconds?: number;
};

type GoogleRefreshTokenResponse = {
  access_token?: unknown;
  expires_in?: unknown;
  scope?: unknown;
};

export const googleCalendarReconnectError =
  "Google Calendar connection unavailable; reconnect Google Calendar";

const googleTokenEndpoint = "https://oauth2.googleapis.com/token";
const defaultRefreshSkewSeconds = 300;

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
      if (error) {
        throw error;
      }
      if (data == null) {
        return null;
      }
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
      if (error) {
        throw error;
      }
    },
  };
}

export function googleCalendarAccessTokenProvider(
  options: GoogleCalendarAccessTokenProviderOptions = {},
): GoogleAccessTokenProvider {
  return {
    async accessTokenFor(userId) {
      const nowSeconds = Math.floor(
        (options.now?.() ?? new Date()).getTime() /
          1000,
      );
      const refreshSkewSeconds = options.refreshSkewSeconds ??
        defaultRefreshSkewSeconds;

      const tokenStore = tokenStoreForOptions(options);
      const tokenSet = await loadStoredTokens(tokenStore, userId);
      if (tokenSet == null) {
        throw reconnectError();
      }

      const storedAccessToken = tokenSet.accessToken?.trim();
      if (
        storedAccessToken &&
        tokenSet.expiresAt != null &&
        tokenSet.expiresAt > nowSeconds + refreshSkewSeconds
      ) {
        return storedAccessToken;
      }

      const refreshToken = tokenSet.refreshToken?.trim();
      if (!refreshToken) {
        throw reconnectError();
      }

      const credentials = googleOAuthClientCredentials(options.env ?? Deno.env);
      if (credentials == null) {
        throw reconnectError();
      }

      const refreshed = await refreshGoogleAccessToken({
        fetch: options.fetch ?? fetch,
        refreshToken,
        clientId: credentials.clientId,
        clientSecret: credentials.clientSecret,
      });
      const accessToken = refreshed.access_token;
      if (typeof accessToken !== "string" || !accessToken.trim()) {
        throw reconnectError();
      }
      const refreshedAccessToken = accessToken.trim();

      const expiresIn = secondsFromRefreshResponse(refreshed.expires_in);
      const scopes = typeof refreshed.scope === "string"
        ? refreshed.scope.split(/\s+/).filter((scope) => scope.length > 0)
        : tokenSet.scopes;
      const refreshedTokenSet: GoogleStoredTokenSet = {
        userId,
        accessToken: refreshedAccessToken,
        refreshToken,
        expiresAt: nowSeconds + expiresIn,
        scopes,
      };
      await saveStoredTokens(tokenStore, refreshedTokenSet);

      return refreshedAccessToken;
    },
  };
}

function tokenStoreForOptions(
  options: GoogleCalendarAccessTokenProviderOptions,
): GoogleTokenStore {
  try {
    return options.store ?? supabaseGoogleTokenStore();
  } catch (_) {
    throw reconnectError();
  }
}

async function loadStoredTokens(
  tokenStore: GoogleTokenStore,
  userId: string,
): Promise<GoogleStoredTokenSet | null> {
  try {
    return await tokenStore.load(userId);
  } catch (_) {
    throw reconnectError();
  }
}

async function saveStoredTokens(
  tokenStore: GoogleTokenStore,
  tokenSet: GoogleStoredTokenSet,
): Promise<void> {
  try {
    await tokenStore.save(tokenSet);
  } catch (_) {
    throw reconnectError();
  }
}

function googleOAuthClientCredentials(
  env: EnvLike,
): { clientId: string; clientSecret: string } | null {
  const clientId = env.get("GOOGLE_OAUTH_CLIENT_ID") ??
    env.get("GOOGLE_CLIENT_ID");
  const clientSecret = env.get("GOOGLE_OAUTH_CLIENT_SECRET") ??
    env.get("GOOGLE_CLIENT_SECRET");
  if (!clientId?.trim() || !clientSecret?.trim()) {
    return null;
  }
  return { clientId: clientId.trim(), clientSecret: clientSecret.trim() };
}

async function refreshGoogleAccessToken(options: {
  fetch: FetchLike;
  refreshToken: string;
  clientId: string;
  clientSecret: string;
}): Promise<GoogleRefreshTokenResponse> {
  const body = new URLSearchParams();
  body.set("grant_type", "refresh_token");
  body.set("refresh_token", options.refreshToken);
  body.set("client_id", options.clientId);
  body.set("client_secret", options.clientSecret);

  let response: Response;
  try {
    response = await options.fetch(googleTokenEndpoint, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body,
    });
  } catch (_) {
    throw reconnectError();
  }

  if (!response.ok) {
    throw reconnectError();
  }

  try {
    return await response.json() as GoogleRefreshTokenResponse;
  } catch (_) {
    throw reconnectError();
  }
}

function secondsFromRefreshResponse(expiresIn: unknown): number {
  const parsed = typeof expiresIn === "number"
    ? expiresIn
    : typeof expiresIn === "string"
    ? Number(expiresIn)
    : NaN;
  return Number.isFinite(parsed) && parsed > 0 ? Math.floor(parsed) : 3600;
}

function reconnectError(): Error {
  return new Error(googleCalendarReconnectError);
}
