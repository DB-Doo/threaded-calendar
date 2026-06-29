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
