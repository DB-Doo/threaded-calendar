import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleCalendarSync } from "./index.ts";
import type { CalendarSyncCard } from "./types.ts";

const baseCard: CalendarSyncCard = {
  id: "card-1",
  threadId: "thread-1",
  title: "Supplier quote",
  startsAt: "2026-05-19T10:00:00.000Z",
  endsAt: "2026-05-19T11:00:00.000Z",
  googleCalendarId: "primary",
};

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
    },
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
    },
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
    },
  );

  assertEquals(deleteCalls, [card]);
  assertEquals(response, {
    ok: true,
    googleEventId: "google-existing-1",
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
    },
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
    },
  );

  assertEquals(response, {
    ok: false,
    errorMessage: "Calendar sync failed",
  });
});
