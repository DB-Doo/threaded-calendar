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
    "supabase integration stores tokens with service role and denies authenticated client access (requires SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY)",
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
      const { error: signInError } = await anonClient.auth.signInWithPassword({
        email,
        password,
      });
      assert(!signInError, signInError?.message);

      const expectedTokenSet = {
        userId,
        accessToken: "service-access",
        refreshToken: "service-refresh",
        expiresAt: 1_700_000_000,
        scopes: ["scope-a", "scope-b"],
      };

      await store.save(expectedTokenSet);

      assertEquals(await store.load(userId), expectedTokenSet);

      const directSelect = await anonClient
        .from("google_oauth_tokens")
        .select()
        .eq("owner_id", userId);
      if (directSelect.error == null) {
        assertEquals(
          directSelect.data,
          [],
          "Authenticated client unexpectedly read google_oauth_tokens",
        );
      }

      await anonClient
        .from("google_oauth_tokens")
        .upsert({
          owner_id: userId,
          access_token: "auth-upserted-access",
          refresh_token: "auth-upserted-refresh",
          expires_at: new Date(1_800_000_000_000).toISOString(),
          scopes: ["auth-upserted-scope"],
        });
      assertEquals(await store.load(userId), expectedTokenSet);

      await anonClient
        .from("google_oauth_tokens")
        .update({
          access_token: "auth-updated-access",
          refresh_token: "auth-updated-refresh",
          scopes: ["auth-updated-scope"],
        })
        .eq("owner_id", userId);
      assertEquals(await store.load(userId), expectedTokenSet);

      await anonClient
        .from("google_oauth_tokens")
        .delete()
        .eq("owner_id", userId);
      assertEquals(await store.load(userId), expectedTokenSet);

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
