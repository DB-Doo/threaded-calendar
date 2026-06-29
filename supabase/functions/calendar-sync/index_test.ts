// deno-lint-ignore-file require-await
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleCalendarSync, handleCalendarSyncHttpRequest } from "./index.ts";
import type { GoogleCalendarClient } from "./google_calendar_client.ts";
import type {
  CalendarImportedEvent,
  CalendarImportRequest,
  CalendarSyncCard,
  CalendarSyncContext,
  CalendarSyncRequest,
} from "./types.ts";

const baseCard: CalendarSyncCard = {
  id: "card-1",
  threadId: "thread-1",
  title: "Supplier quote",
  startsAt: "2026-05-19T10:00:00.000Z",
  endsAt: "2026-05-19T11:00:00.000Z",
  googleCalendarId: "primary",
};

const syncContext: CalendarSyncContext = { userId: "user-1" };

// Unit tests use unsigned JWT-shaped tokens because Supabase verifies the
// Authorization JWT before this handler runs in deployed Edge Functions.
function supabaseVerifiedAuthorizationHeader(userId = "user-1"): string {
  const encode = (value: unknown) =>
    btoa(JSON.stringify(value))
      .replaceAll("=", "")
      .replaceAll("+", "-")
      .replaceAll("/", "_");
  return `Bearer ${encode({ alg: "none" })}.${encode({ sub: userId })}.`;
}

function validTwoPartAuthorizationHeader(userId = "user-1"): string {
  return supabaseVerifiedAuthorizationHeader(userId).slice(0, -1);
}

function recordingGoogleClient(calls: string[]): GoogleCalendarClient {
  return {
    createEvent: async () => {
      calls.push("create");
      return { id: "unused", updated: "unused" };
    },
    updateEvent: async () => {
      calls.push("update");
      return { id: "unused", updated: "unused" };
    },
    deleteEvent: async () => {
      calls.push("delete");
    },
    importEvents: async () => {
      calls.push("import");
      return { events: [] };
    },
  };
}

Deno.test("create writes to Google and returns event mapping", async () => {
  const createCalls: CalendarSyncCard[] = [];

  const response = await handleCalendarSync(
    {
      operation: "create",
      card: baseCard,
    },
    {
      createEvent: async (card) => {
        createCalls.push(card);
        return {
          id: "google-created-1",
          updated: "2026-05-19T10:01:00.000Z",
        };
      },
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(createCalls, [baseCard]);
  assertEquals(response, {
    ok: true,
    googleEventId: "google-created-1",
    updated: "2026-05-19T10:01:00.000Z",
  });
});

Deno.test("update writes to Google and returns event mapping", async () => {
  const updateCalls: CalendarSyncCard[] = [];
  const card = { ...baseCard, googleEventId: "google-existing-1" };

  const response = await handleCalendarSync(
    {
      operation: "update",
      card,
    },
    {
      createEvent: async () => ({ id: "unused", updated: "unused" }),
      updateEvent: async (updatedCard) => {
        updateCalls.push(updatedCard);
        return {
          id: "google-updated-1",
          updated: "2026-05-19T10:02:00.000Z",
        };
      },
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(updateCalls, [card]);
  assertEquals(response, {
    ok: true,
    googleEventId: "google-updated-1",
    updated: "2026-05-19T10:02:00.000Z",
  });
});

Deno.test("delete calls Google and returns the existing google event id", async () => {
  const deleteCalls: CalendarSyncCard[] = [];
  const card = { ...baseCard, googleEventId: "google-existing-1" };

  const response = await handleCalendarSync(
    {
      operation: "delete",
      card,
    },
    {
      createEvent: async () => ({ id: "unused", updated: "unused" }),
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async (deletedCard) => {
        deleteCalls.push(deletedCard);
      },
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(deleteCalls, [card]);
  assertEquals(response, {
    ok: true,
    googleEventId: "google-existing-1",
  });
});

Deno.test("passes authenticated user context to Google client", async () => {
  const contexts: CalendarSyncContext[] = [];

  await handleCalendarSync(
    {
      operation: "create",
      card: baseCard,
    },
    {
      createEvent: async (_card, context) => {
        contexts.push(context);
        return {
          id: "google-created-1",
          updated: "2026-05-19T10:01:00.000Z",
        };
      },
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(contexts, [syncContext]);
});

Deno.test("invalid operation returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "sync",
      card: { ...baseCard, googleEventId: "google-existing-1" },
    } as unknown as CalendarSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "Unsupported calendar operation",
  });
});

Deno.test("missing operation returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    { card: baseCard } as unknown as CalendarSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "Unsupported calendar operation",
  });
});

Deno.test("missing card returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    { operation: "create" } as unknown as CalendarSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "Calendar sync card is required",
  });
});

Deno.test("blank google calendar id returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "create",
      card: { ...baseCard, googleCalendarId: " " },
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "googleCalendarId is required",
  });
});

Deno.test("non-string notes returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "create",
      card: { ...baseCard, notes: 7 },
    } as unknown as CalendarSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "Calendar sync card is required",
  });
});

Deno.test("invalid start timestamp returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "create",
      card: { ...baseCard, startsAt: "not-a-date" },
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "startsAt must be a valid timestamp",
  });
});

Deno.test("update without googleEventId returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "update",
      card: baseCard,
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "googleEventId is required for update",
  });
});

Deno.test("delete with empty googleEventId returns error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "delete",
      card: { ...baseCard, googleEventId: "" },
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "googleEventId is required for delete",
  });
});

Deno.test("thrown Error returns ok false with the message", async () => {
  const response = await handleCalendarSync(
    {
      operation: "create",
      card: baseCard,
    },
    {
      createEvent: async () => {
        throw new Error("Google quota exceeded");
      },
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(response, {
    ok: false,
    errorMessage: "Google quota exceeded",
  });
});

Deno.test("thrown non-Error returns ok false with Calendar sync failed", async () => {
  const response = await handleCalendarSync(
    {
      operation: "create",
      card: baseCard,
    },
    {
      createEvent: async () => {
        throw "Google quota exceeded";
      },
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
    syncContext,
  );

  assertEquals(response, {
    ok: false,
    errorMessage: "Calendar sync failed",
  });
});

Deno.test("import returns Google Calendar events for date range", async () => {
  const importCalls: CalendarImportRequest[] = [];
  const contexts: CalendarSyncContext[] = [];
  const importedEvents: CalendarImportedEvent[] = [
    {
      googleCalendarId: "primary",
      googleEventId: "google-event-1",
      title: "Imported planning",
      notes: "Bring notes",
      startsAt: "2026-05-20T15:00:00.000Z",
      endsAt: "2026-05-20T16:00:00.000Z",
      updated: "2026-05-19T18:00:00.000Z",
    },
  ];

  const response = await handleCalendarSync(
    {
      operation: "import",
      startsAt: "2026-05-20T00:00:00.000Z",
      endsAt: "2026-05-21T00:00:00.000Z",
      syncToken: "sync-token-1",
    },
    {
      createEvent: async () => ({ id: "unused", updated: "unused" }),
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async (request, context) => {
        importCalls.push(request);
        contexts.push(context);
        return {
          events: importedEvents,
          syncToken: "sync-token-2",
          contextUserId: "user-1",
        };
      },
    },
    syncContext,
  );

  assertEquals(importCalls, [{
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
    syncToken: "sync-token-1",
  }]);
  assertEquals(contexts, [syncContext]);
  assertEquals(response, {
    ok: true,
    events: importedEvents,
    syncToken: "sync-token-2",
    contextUserId: "user-1",
  });
});

Deno.test("invalid import startsAt returns controlled error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "import",
      startsAt: "not-a-date",
      endsAt: "2026-05-21T00:00:00.000Z",
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "startsAt must be a valid timestamp",
  });
});

Deno.test("invalid import endsAt returns controlled error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "import",
      startsAt: "2026-05-20T00:00:00.000Z",
      endsAt: "not-a-date",
    },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "endsAt must be a valid timestamp",
  });
});

Deno.test("non-string import syncToken returns controlled error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleCalendarSync(
    {
      operation: "import",
      startsAt: "2026-05-20T00:00:00.000Z",
      endsAt: "2026-05-21T00:00:00.000Z",
      syncToken: 7,
    } as unknown as CalendarSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "syncToken must be a string",
  });
});

Deno.test("http handler rejects non-post requests", async () => {
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync"),
  );

  assertEquals(response.status, 405);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "POST required",
  });
});

Deno.test("http handler accepts preflight requests", async () => {
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", { method: "OPTIONS" }),
  );

  assertEquals(response.status, 204);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(
    response.headers.get("access-control-allow-methods"),
    "POST, OPTIONS",
  );
});

Deno.test("http handler requires an authenticated user", async () => {
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", {
      method: "POST",
      body: JSON.stringify({ operation: "create", card: baseCard }),
    }),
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
      validTwoPartAuthorizationHeader("two-part-user"),
      "Bearer header.payload",
      "Bearer header.not-base64.signature",
      supabaseVerifiedAuthorizationHeader(" "),
      "bearer header.payload.signature",
    ]
  ) {
    const response = await handleCalendarSyncHttpRequest(
      new Request("http://localhost/calendar-sync", {
        method: "POST",
        headers: { authorization },
        body: JSON.stringify({ operation: "create", card: baseCard }),
      }),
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
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", {
      method: "POST",
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: "{",
    }),
  );

  assertEquals(response.status, 400);
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "Invalid JSON body",
  });
});

Deno.test("http handler invokes the sync contract", async () => {
  const contexts: CalendarSyncContext[] = [];
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", {
      method: "POST",
      headers: {
        authorization: supabaseVerifiedAuthorizationHeader("user-http"),
      },
      body: JSON.stringify({ operation: "create", card: baseCard }),
    }),
    {
      createEvent: async (_card, context) => {
        contexts.push(context);
        return {
          id: "google-created-1",
          updated: "2026-05-19T10:01:00.000Z",
        };
      },
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async () => ({ events: [] }),
    },
  );

  assertEquals(response.status, 200);
  assertEquals(contexts, [{ userId: "user-http" }]);
  assertEquals(await response.json(), {
    ok: true,
    googleEventId: "google-created-1",
    updated: "2026-05-19T10:01:00.000Z",
  });
});

Deno.test("http handler can invoke import with an injected client", async () => {
  const importCalls: CalendarImportRequest[] = [];
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", {
      method: "POST",
      headers: {
        authorization: supabaseVerifiedAuthorizationHeader("user-http"),
      },
      body: JSON.stringify({
        operation: "import",
        startsAt: "2026-05-20T00:00:00.000Z",
        endsAt: "2026-05-21T00:00:00.000Z",
      }),
    }),
    {
      createEvent: async () => ({ id: "unused", updated: "unused" }),
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
      importEvents: async (request) => {
        importCalls.push(request);
        return {
          events: [{
            googleCalendarId: "primary",
            googleEventId: "google-event-1",
            title: "Imported planning",
            startsAt: "2026-05-20T15:00:00.000Z",
            endsAt: "2026-05-20T16:00:00.000Z",
          }],
          contextUserId: "user-http",
        };
      },
    },
  );

  assertEquals(response.status, 200);
  assertEquals(importCalls, [{
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
  }]);
  assertEquals(await response.json(), {
    ok: true,
    events: [{
      googleCalendarId: "primary",
      googleEventId: "google-event-1",
      title: "Imported planning",
      startsAt: "2026-05-20T15:00:00.000Z",
      endsAt: "2026-05-20T16:00:00.000Z",
    }],
    contextUserId: "user-http",
  });
});

Deno.test("http handler default client returns controlled reconnect error", async () => {
  const response = await handleCalendarSyncHttpRequest(
    new Request("http://localhost/calendar-sync", {
      method: "POST",
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: JSON.stringify({
        operation: "import",
        startsAt: "2026-05-20T00:00:00.000Z",
        endsAt: "2026-05-21T00:00:00.000Z",
      }),
    }),
  );

  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    ok: false,
    errorMessage:
      "Google Calendar connection unavailable; reconnect Google Calendar",
  });
});
