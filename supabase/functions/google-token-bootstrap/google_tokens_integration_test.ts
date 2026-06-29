import {
  assert,
  assertEquals,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { supabaseGoogleTokenStore } from "../_shared/google_tokens.ts";

const requiredEnv = [
  "SUPABASE_URL",
  "SUPABASE_ANON_KEY",
  "SUPABASE_SERVICE_ROLE_KEY",
] as const;

const missingEnv = requiredEnv.filter((name) => !Deno.env.get(name));

Deno.test("google oauth token migration enables RLS and denies client access", async () => {
  const migration = await Deno.readTextFile(
    new URL("../../migrations/0002_google_oauth_tokens.sql", import.meta.url),
  );

  assert(
    migration.includes(
      "alter table public.google_oauth_tokens enable row level security",
    ),
  );
  assert(
    migration.includes(
      'create policy "google_oauth_tokens_no_client_access"',
    ),
  );
  assert(migration.includes("using (false)"));
  assert(migration.includes("with check (false)"));
});

Deno.test({
  name:
    "supabase integration stores tokens with service role and denies anon table writes (requires SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY)",
  ignore: missingEnv.length > 0,
  async fn() {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const serviceClient = createClient(supabaseUrl, serviceRoleKey);
    const anonClient = createClient(supabaseUrl, anonKey);
    const store = supabaseGoogleTokenStore();

    const email = `google-token-${crypto.randomUUID()}@example.invalid`;
    const password = `${crypto.randomUUID()}Aa1!`;
    const { data: createdUser, error: createError } = await serviceClient.auth
      .admin
      .createUser({
        email,
        password,
        email_confirm: true,
      });
    assert(!createError, createError?.message);

    const userId = createdUser.user?.id;
    assert(
      typeof userId === "string" && userId.length > 0,
      "Expected service role auth user creation to return a user id",
    );

    let shouldCleanupUser = true;
    try {
      const deniedInsert = await anonClient
        .from("google_oauth_tokens")
        .insert({
          owner_id: userId,
          access_token: "anon-access",
          refresh_token: "anon-refresh",
          expires_at: new Date(1_700_000_000_000).toISOString(),
          scopes: ["anon-scope"],
        });
      assert(
        deniedInsert.error != null,
        "Anon client unexpectedly wrote google_oauth_tokens",
      );

      await store.save({
        userId,
        accessToken: "service-access",
        refreshToken: "service-refresh",
        expiresAt: 1_700_000_000,
        scopes: ["scope-a", "scope-b"],
      });

      assertEquals(await store.load(userId), {
        userId,
        accessToken: "service-access",
        refreshToken: "service-refresh",
        expiresAt: 1_700_000_000,
        scopes: ["scope-a", "scope-b"],
      });

      const { error: deleteError } = await serviceClient.auth.admin.deleteUser(
        userId,
      );
      assert(!deleteError, deleteError?.message);
      shouldCleanupUser = false;

      assertEquals(await store.load(userId), null);
    } finally {
      if (shouldCleanupUser) {
        await serviceClient
          .from("google_oauth_tokens")
          .delete()
          .eq("owner_id", userId);
        await serviceClient.auth.admin.deleteUser(userId);
      }
    }
  },
});
