// deno-lint-ignore-file require-await
import {
  assertEquals,
  assertRejects,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import { GoogleCalendarRestClient } from "./google_calendar_client.ts";
import type { CalendarSyncCard } from "./types.ts";

type RecordedRequest = {
  url: string;
  method: string;
  authorization: string | null;
  body: unknown;
};

function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return new Response(JSON.stringify(body), {
    status: init.status ?? 200,
    headers: { "content-type": "application/json", ...init.headers },
  });
}

function parseBody(init?: RequestInit): unknown {
  return typeof init?.body === "string" ? JSON.parse(init.body) : undefined;
}

const card: CalendarSyncCard = {
  id: "card-1",
  threadId: "thread-1",
  title: "Supplier quote",
  startsAt: "2026-05-19T10:00:00.000Z",
  endsAt: "2026-05-19T11:00:00.000Z",
  googleCalendarId: "calendar/with spaces",
};

Deno.test("importEvents lists owned calendars, excludes non-owned calendars, and preserves event source ids", async () => {
  const requests: RecordedRequest[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: {
      accessTokenFor: async (userId) => {
        assertEquals(userId, "user-1");
        return "access-token-1";
      },
    },
    fetch: async (input, init) => {
      const url = String(input);
      requests.push({
        url,
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        body: parseBody(init),
      });

      if (
        url === "https://www.googleapis.com/calendar/v3/users/me/calendarList"
      ) {
        return jsonResponse({
          items: [
            { id: "primary", accessRole: "owner" },
            { id: "team@example.com", accessRole: "reader" },
            { id: "owned/slash", accessRole: "owner" },
          ],
        });
      }

      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z"
      ) {
        return jsonResponse({
          nextSyncToken: "sync-primary",
          items: [
            {
              id: "event-1",
              summary: "Planning",
              description: "Bring notes",
              start: { dateTime: "2026-05-20T15:00:00-05:00" },
              end: { dateTime: "2026-05-20T16:00:00-05:00" },
              updated: "2026-05-19T18:00:00.000Z",
            },
            {
              id: "event-2",
              start: { date: "2026-05-20" },
              end: { date: "2026-05-22" },
            },
          ],
        });
      }

      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/owned%2Fslash/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z"
      ) {
        return jsonResponse({
          nextSyncToken: "sync-owned",
          items: [
            {
              id: "event-3",
              summary: "",
              start: { dateTime: "2026-05-20T17:00:00.000Z" },
              end: { dateTime: "2026-05-20T18:00:00.000Z" },
            },
          ],
        });
      }

      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importEvents({
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
    syncToken: "ignored-with-multiple-calendars",
  }, { userId: "user-1" });

  assertEquals(
    requests.map((request) => request.url),
    [
      "https://www.googleapis.com/calendar/v3/users/me/calendarList",
      "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z",
      "https://www.googleapis.com/calendar/v3/calendars/owned%2Fslash/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z",
    ],
  );
  assertEquals(
    requests.map((request) => request.authorization),
    ["Bearer access-token-1", "Bearer access-token-1", "Bearer access-token-1"],
  );
  assertEquals(result, {
    events: [
      {
        googleCalendarId: "primary",
        googleEventId: "event-1",
        title: "Planning",
        notes: "Bring notes",
        startsAt: "2026-05-20T15:00:00-05:00",
        endsAt: "2026-05-20T16:00:00-05:00",
        updated: "2026-05-19T18:00:00.000Z",
      },
      {
        googleCalendarId: "primary",
        googleEventId: "event-2",
        title: "Untitled event",
        startsAt: "2026-05-20T00:00:00.000Z",
        endsAt: "2026-05-21T23:59:59.000Z",
      },
      {
        googleCalendarId: "owned/slash",
        googleEventId: "event-3",
        title: "Untitled event",
        startsAt: "2026-05-20T17:00:00.000Z",
        endsAt: "2026-05-20T18:00:00.000Z",
      },
    ],
    contextUserId: "user-1",
  });
});

Deno.test("importEvents sends only syncToken when importing one owned calendar incrementally", async () => {
  const eventUrls: string[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input) => {
      const url = String(input);
      if (
        url === "https://www.googleapis.com/calendar/v3/users/me/calendarList"
      ) {
        return jsonResponse({
          items: [{ id: "primary", accessRole: "owner" }],
        });
      }
      eventUrls.push(url);
      return jsonResponse({ items: [], nextSyncToken: "sync-next" });
    },
  });

  const result = await client.importEvents({
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
    syncToken: "sync-current",
  }, { userId: "user-1" });

  assertEquals(eventUrls, [
    "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&syncToken=sync-current",
  ]);
  assertEquals(result.syncToken, "sync-next");
});

Deno.test("importEvents maps cancelled Google events to tombstones", async () => {
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: {
      accessTokenFor: () => Promise.resolve("access-token-1"),
    },
    fetch: (input) => {
      const url = String(input);
      if (
        url === "https://www.googleapis.com/calendar/v3/users/me/calendarList"
      ) {
        return Promise.resolve(jsonResponse({
          items: [{ id: "primary", accessRole: "owner" }],
        }));
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&syncToken=sync-current"
      ) {
        return Promise.resolve(jsonResponse({
          items: [{
            id: "cancelled-event-1",
            status: "cancelled",
            updated: "2026-05-20T12:00:00.000Z",
          }],
          nextSyncToken: "sync-next",
        }));
      }
      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importEvents({
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
    syncToken: "sync-current",
  }, { userId: "user-1" });

  assertEquals(result, {
    events: [{
      googleCalendarId: "primary",
      googleEventId: "cancelled-event-1",
      status: "cancelled",
      updated: "2026-05-20T12:00:00.000Z",
    }],
    syncToken: "sync-next",
    contextUserId: "user-1",
  });
});

Deno.test("importEvents retries stale single-calendar syncToken as full ranged import", async () => {
  const eventUrls: string[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: {
      accessTokenFor: () => Promise.resolve("access-token-1"),
    },
    fetch: (input) => {
      const url = String(input);
      if (
        url === "https://www.googleapis.com/calendar/v3/users/me/calendarList"
      ) {
        return Promise.resolve(jsonResponse({
          items: [{ id: "primary", accessRole: "owner" }],
        }));
      }
      eventUrls.push(url);
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&syncToken=stale-sync-token"
      ) {
        return Promise.resolve(
          new Response("stale sync token", { status: 410 }),
        );
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z"
      ) {
        return Promise.resolve(jsonResponse({
          items: [{
            id: "event-after-retry",
            summary: "Recovered event",
            start: { dateTime: "2026-05-20T15:00:00.000Z" },
            end: { dateTime: "2026-05-20T16:00:00.000Z" },
          }],
          nextSyncToken: "fresh-sync-token",
        }));
      }
      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importEvents({
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
    syncToken: "stale-sync-token",
  }, { userId: "user-1" });

  assertEquals(eventUrls, [
    "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&syncToken=stale-sync-token",
    "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z",
  ]);
  assertEquals(result.syncToken, "fresh-sync-token");
  assertEquals(result.events.map((event) => event.googleEventId), [
    "event-after-retry",
  ]);
});

Deno.test("create update and delete use Google Calendar HTTP contract", async () => {
  const requests: RecordedRequest[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input, init) => {
      requests.push({
        url: String(input),
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        body: parseBody(init),
      });

      if (init?.method === "DELETE") {
        return new Response(null, { status: 204 });
      }
      return jsonResponse({
        id: init?.method === "POST" ? "created-event" : "updated-event",
        updated: "2026-05-19T10:01:00.000Z",
      });
    },
  });

  const createResult = await client.createEvent(card, { userId: "user-1" });
  const updateResult = await client.updateEvent({
    ...card,
    googleEventId: "event/with spaces",
  }, { userId: "user-1" });
  await client.deleteEvent({
    ...card,
    googleEventId: "event/with spaces",
  }, { userId: "user-1" });

  assertEquals(createResult, {
    id: "created-event",
    updated: "2026-05-19T10:01:00.000Z",
  });
  assertEquals(updateResult, {
    id: "updated-event",
    updated: "2026-05-19T10:01:00.000Z",
  });
  assertEquals(requests, [
    {
      url:
        "https://www.googleapis.com/calendar/v3/calendars/calendar%2Fwith%20spaces/events",
      method: "POST",
      authorization: "Bearer access-token-1",
      body: {
        summary: "Supplier quote",
        start: { dateTime: "2026-05-19T10:00:00.000Z" },
        end: { dateTime: "2026-05-19T11:00:00.000Z" },
      },
    },
    {
      url:
        "https://www.googleapis.com/calendar/v3/calendars/calendar%2Fwith%20spaces/events/event%2Fwith%20spaces",
      method: "PATCH",
      authorization: "Bearer access-token-1",
      body: {
        summary: "Supplier quote",
        start: { dateTime: "2026-05-19T10:00:00.000Z" },
        end: { dateTime: "2026-05-19T11:00:00.000Z" },
      },
    },
    {
      url:
        "https://www.googleapis.com/calendar/v3/calendars/calendar%2Fwith%20spaces/events/event%2Fwith%20spaces",
      method: "DELETE",
      authorization: "Bearer access-token-1",
      body: undefined,
    },
  ]);
});

Deno.test("create and update map notes to Google event description", async () => {
  const requests: RecordedRequest[] = [];
  const cardWithNotes = {
    ...card,
    notes: "Bring the contract",
  };
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input, init) => {
      requests.push({
        url: String(input),
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        body: parseBody(init),
      });
      return jsonResponse({
        id: init?.method === "POST" ? "created-event" : "updated-event",
        updated: "2026-05-19T10:01:00.000Z",
      });
    },
  });

  await client.createEvent(cardWithNotes, { userId: "user-1" });
  await client.updateEvent({
    ...cardWithNotes,
    googleEventId: "google-event-1",
  }, { userId: "user-1" });

  assertEquals(requests.map((request) => request.body), [
    {
      summary: "Supplier quote",
      description: "Bring the contract",
      start: { dateTime: "2026-05-19T10:00:00.000Z" },
      end: { dateTime: "2026-05-19T11:00:00.000Z" },
    },
    {
      summary: "Supplier quote",
      description: "Bring the contract",
      start: { dateTime: "2026-05-19T10:00:00.000Z" },
      end: { dateTime: "2026-05-19T11:00:00.000Z" },
    },
  ]);
});

Deno.test("explicit null notes clears Google event description", async () => {
  const requests: RecordedRequest[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: {
      accessTokenFor: () => Promise.resolve("access-token-1"),
    },
    fetch: (input, init) => {
      requests.push({
        url: String(input),
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        body: parseBody(init),
      });
      return Promise.resolve(jsonResponse({
        id: "updated-event",
        updated: "2026-05-19T10:01:00.000Z",
      }));
    },
  });

  await client.updateEvent({
    ...card,
    googleEventId: "google-event-1",
    notes: null,
  }, { userId: "user-1" });

  assertEquals(requests.map((request) => request.body), [
    {
      summary: "Supplier quote",
      description: "",
      start: { dateTime: "2026-05-19T10:00:00.000Z" },
      end: { dateTime: "2026-05-19T11:00:00.000Z" },
    },
  ]);
});

Deno.test("update and delete require googleEventId", async () => {
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => jsonResponse({}),
  });

  await assertRejects(
    () => client.updateEvent(card, { userId: "user-1" }),
    Error,
    "googleEventId is required for update",
  );
  await assertRejects(
    () => client.deleteEvent(card, { userId: "user-1" }),
    Error,
    "googleEventId is required for delete",
  );
});

Deno.test("delete treats already-gone Google events as success", async () => {
  for (const status of [404, 410]) {
    const client = new GoogleCalendarRestClient({
      accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
      fetch: async () => new Response("already gone", { status }),
    });

    await client.deleteEvent({
      ...card,
      googleEventId: "google-event-1",
    }, { userId: "user-1" });
  }
});

Deno.test("delete still throws useful text for other non-ok responses", async () => {
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => new Response("backend down", { status: 503 }),
  });

  const error = await assertRejects(
    () =>
      client.deleteEvent({
        ...card,
        googleEventId: "google-event-1",
      }, { userId: "user-1" }),
    Error,
  );
  assertStringIncludes(
    error.message,
    "Google Calendar API delete failed (503): backend down",
  );
});

Deno.test("create and update require nonblank Google response event ids", async () => {
  for (
    const [operation, responseBody] of [
      ["create missing id", { updated: "2026-05-19T10:01:00.000Z" }],
      ["create blank id", { id: " ", updated: "2026-05-19T10:01:00.000Z" }],
      ["update missing id", { updated: "2026-05-19T10:01:00.000Z" }],
      ["update blank id", { id: " ", updated: "2026-05-19T10:01:00.000Z" }],
    ] as const
  ) {
    const client = new GoogleCalendarRestClient({
      accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
      fetch: async () => jsonResponse(responseBody),
    });

    await assertRejects(
      () =>
        operation.startsWith("create")
          ? client.createEvent(card, { userId: "user-1" })
          : client.updateEvent({
            ...card,
            googleEventId: "google-event-1",
          }, { userId: "user-1" }),
      Error,
      "Google Calendar response missing event id",
    );
  }
});

Deno.test("Google API non-ok responses throw useful text", async () => {
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => new Response("quota denied", { status: 403 }),
  });

  const error = await assertRejects(
    () => client.createEvent(card, { userId: "user-1" }),
    Error,
  );
  assertStringIncludes(
    error.message,
    "Google Calendar API create failed (403): quota denied",
  );
});

Deno.test("importEvents follows calendar list and events pagination", async () => {
  const requests: string[] = [];
  const client = new GoogleCalendarRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input) => {
      const url = String(input);
      requests.push(url);

      if (
        url === "https://www.googleapis.com/calendar/v3/users/me/calendarList"
      ) {
        return jsonResponse({
          items: [{ id: "primary", accessRole: "owner" }],
          nextPageToken: "calendar-page-2",
        });
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/users/me/calendarList?pageToken=calendar-page-2"
      ) {
        return jsonResponse({
          items: [{ id: "second", accessRole: "owner" }],
        });
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z"
      ) {
        return jsonResponse({
          items: [{
            id: "primary-event-1",
            summary: "Primary first page",
            start: { dateTime: "2026-05-20T10:00:00.000Z" },
            end: { dateTime: "2026-05-20T11:00:00.000Z" },
          }],
          nextPageToken: "primary-events-page-2",
        });
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z&pageToken=primary-events-page-2"
      ) {
        return jsonResponse({
          items: [{
            id: "primary-event-2",
            summary: "Primary second page",
            start: { dateTime: "2026-05-20T12:00:00.000Z" },
            end: { dateTime: "2026-05-20T13:00:00.000Z" },
          }],
          nextSyncToken: "primary-sync-token",
        });
      }
      if (
        url ===
          "https://www.googleapis.com/calendar/v3/calendars/second/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z"
      ) {
        return jsonResponse({
          items: [{
            id: "second-event-1",
            summary: "Second calendar",
            start: { dateTime: "2026-05-20T14:00:00.000Z" },
            end: { dateTime: "2026-05-20T15:00:00.000Z" },
          }],
          nextSyncToken: "second-sync-token",
        });
      }

      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importEvents({
    operation: "import",
    startsAt: "2026-05-20T00:00:00.000Z",
    endsAt: "2026-05-21T00:00:00.000Z",
  }, { userId: "user-1" });

  assertEquals(requests, [
    "https://www.googleapis.com/calendar/v3/users/me/calendarList",
    "https://www.googleapis.com/calendar/v3/users/me/calendarList?pageToken=calendar-page-2",
    "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z",
    "https://www.googleapis.com/calendar/v3/calendars/primary/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z&pageToken=primary-events-page-2",
    "https://www.googleapis.com/calendar/v3/calendars/second/events?singleEvents=true&showDeleted=true&timeMin=2026-05-20T00%3A00%3A00.000Z&timeMax=2026-05-21T00%3A00%3A00.000Z",
  ]);
  assertEquals(
    result.events.map((event) => event.googleEventId),
    ["primary-event-1", "primary-event-2", "second-event-1"],
  );
  assertEquals(result.syncToken, undefined);
});
