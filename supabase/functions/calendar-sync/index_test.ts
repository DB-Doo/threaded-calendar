import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleCalendarSync } from "./index.ts";

Deno.test("create writes to Google and returns event mapping", async () => {
  const response = await handleCalendarSync(
    {
      operation: "create",
      card: {
        id: "card-1",
        threadId: "thread-1",
        title: "Supplier quote",
        startsAt: "2026-05-19T10:00:00.000Z",
        endsAt: "2026-05-19T11:00:00.000Z",
        googleCalendarId: "primary",
      },
    },
    {
      createEvent: async () => ({
        id: "google-created-1",
        updated: "2026-05-19T10:01:00.000Z",
      }),
      updateEvent: async () => ({ id: "unused", updated: "unused" }),
      deleteEvent: async () => undefined,
    },
  );

  assertEquals(response.ok, true);
  assertEquals(response.googleEventId, "google-created-1");
});
